CREATE TABLE `eth_work.entity_balance_intervals_clean_20230112_20230712`
CLUSTER BY entity_id
AS
WITH
params AS (
  SELECT
    DATE '2023-01-12' AS start_date,
    DATE '2023-07-12' AS anchor_date
),

/* 1) 2023-07-12 anchor 地址余额 */
anchor_raw AS (
  SELECT
    LOWER(address) AS address,
    CAST(eth_balance_asof_20230712 AS BIGNUMERIC) AS anchor_balance_eth
  FROM `eth_work.base_balance_asof_20230712_v2`
),

/* 2) 地址级日频净变动 */
delta_raw AS (
  SELECT
    DATE(date) AS event_date,
    LOWER(address) AS address,
    CAST(net_delta_eth AS BIGNUMERIC) AS delta_eth
  FROM `eth_work.delta_daily_20230112_20230712`
  WHERE CAST(net_delta_eth AS BIGNUMERIC) != 0
),

/* 3) entity 映射表去重 */
label_map AS (
  SELECT
    LOWER(address) AS address,
    ANY_VALUE(NULLIF(TRIM(entity_id_prelim), '')) AS entity_id_prelim,
    ANY_VALUE(NULLIF(TRIM(name), '')) AS entity_name,
    ANY_VALUE(NULLIF(TRIM(primary_label), '')) AS primary_label
  FROM `eth_work.entity_map_from_combinedalllabels_prelim`
  WHERE address IS NOT NULL
    AND TRIM(address) != ''
  GROUP BY 1
),

/* 4) 地址全集：anchor 出现过 或 样本窗内出现过 delta */
address_universe AS (
  SELECT address FROM anchor_raw
  UNION DISTINCT
  SELECT address FROM delta_raw
),

/* 5) 地址主表：挂接 anchor 余额 + entity 标签，并做 H1 final clean 口径剔除 */
address_master AS (
  SELECT
    u.address,
    COALESCE(a.anchor_balance_eth, CAST(0 AS BIGNUMERIC)) AS anchor_balance_eth,
    l.entity_id_prelim,
    l.entity_name,
    l.primary_label,

    CASE
      WHEN REGEXP_CONTAINS(
        LOWER(COALESCE(l.entity_name, '')),
        r'(beacon deposit contract|withdrawals manager stub|wrapped ether|binance-peg tokens|active pool|stability pool|ceth token|steth|curve\.fi: eth/steth pool|execution layer rewards vault|collateral eth|old contract|diamond proxy)'
      ) THEN 1
      ELSE 0
    END AS exclude_from_clean_universe,

    COALESCE(l.entity_id_prelim, CONCAT('addr:', u.address)) AS entity_id,
    COALESCE(l.entity_name, u.address) AS entity_name_final,
    COALESCE(l.primary_label, 'unlabeled') AS primary_label_final
  FROM address_universe u
  LEFT JOIN anchor_raw a
    USING (address)
  LEFT JOIN label_map l
    USING (address)
),

/* 6) 清洗后的地址宇宙 */
clean_addresses AS (
  SELECT *
  FROM address_master
  WHERE exclude_from_clean_universe = 0
),

/* 7) anchor 日 entity 余额 */
entity_anchor AS (
  SELECT
    entity_id,
    ANY_VALUE(entity_name_final) AS entity_name,
    ANY_VALUE(primary_label_final) AS primary_label,
    SUM(anchor_balance_eth) AS anchor_balance_eth
  FROM clean_addresses
  GROUP BY entity_id
),

/* 8) entity 级日频 delta */
entity_delta_daily AS (
  SELECT
    d.event_date,
    c.entity_id,
    SUM(d.delta_eth) AS delta_eth
  FROM delta_raw d
  JOIN clean_addresses c
    ON d.address = c.address
  GROUP BY 1, 2
),

/* 9) 每个 entity 在整个样本窗内的 delta 总和 */
entity_total_delta AS (
  SELECT
    entity_id,
    SUM(delta_eth) AS total_delta_eth
  FROM entity_delta_daily
  GROUP BY 1
),

/* 10) 起始日 2023-01-12 当天的 delta（若该 entity 当天有变化） */
entity_startday_delta AS (
  SELECT
    d.entity_id,
    SUM(d.delta_eth) AS delta_on_start_date
  FROM entity_delta_daily d
  CROSS JOIN params p
  WHERE d.event_date = p.start_date
  GROUP BY 1
),

/* 11) 每个 event date 上的 entity 余额点
   balance_t = anchor_balance - sum_{s > t} delta_s
             = anchor_balance - (total_delta - cumulative_delta_up_to_t)
*/
entity_event_points AS (
  SELECT
    d.entity_id,
    a.entity_name,
    a.primary_label,
    d.event_date AS point_date,
    a.anchor_balance_eth
      - (
          COALESCE(t.total_delta_eth, CAST(0 AS BIGNUMERIC))
          - SUM(d.delta_eth) OVER (
              PARTITION BY d.entity_id
              ORDER BY d.event_date
              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
            )
        ) AS balance_eth
  FROM entity_delta_daily d
  JOIN entity_anchor a
    USING (entity_id)
  LEFT JOIN entity_total_delta t
    USING (entity_id)
),

/* 12) 每个 entity 在样本起始日 2023-01-12 的余额点 */
entity_start_points AS (
  SELECT
    a.entity_id,
    a.entity_name,
    a.primary_label,
    p.start_date AS point_date,
    a.anchor_balance_eth
      - (
          COALESCE(t.total_delta_eth, CAST(0 AS BIGNUMERIC))
          - COALESCE(s.delta_on_start_date, CAST(0 AS BIGNUMERIC))
        ) AS balance_eth
  FROM entity_anchor a
  CROSS JOIN params p
  LEFT JOIN entity_total_delta t
    USING (entity_id)
  LEFT JOIN entity_startday_delta s
    USING (entity_id)
),

/* 13) 合并所有“余额变化点” */
all_points_raw AS (
  SELECT * FROM entity_start_points
  UNION ALL
  SELECT * FROM entity_event_points
),

/* 14) 同一 entity 同一天若重复，去重 */
all_points AS (
  SELECT
    entity_id,
    ANY_VALUE(entity_name) AS entity_name,
    ANY_VALUE(primary_label) AS primary_label,
    point_date,
    ANY_VALUE(balance_eth) AS balance_eth
  FROM all_points_raw
  GROUP BY 1, 4
),

/* 15) 由点构造区间：从本点日期开始，到下一个变化点前一日结束 */
intervals AS (
  SELECT
    entity_id,
    entity_name,
    primary_label,
    point_date AS start_date,
    COALESCE(
      DATE_SUB(
        LEAD(point_date) OVER (
          PARTITION BY entity_id
          ORDER BY point_date
        ),
        INTERVAL 1 DAY
      ),
      (SELECT anchor_date FROM params)
    ) AS end_date,
    CAST(balance_eth AS BIGNUMERIC) AS entity_balance_eth
  FROM all_points
)

SELECT
  entity_id,
  entity_name,
  primary_label,
  start_date,
  end_date,
  entity_balance_eth
FROM intervals
WHERE start_date <= end_date
  AND entity_balance_eth > 0;
