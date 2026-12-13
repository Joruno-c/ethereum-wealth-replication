CREATE TABLE `eth_work.hhi_daily_20230112_20230712_entity_clean_final` AS
WITH params AS (
  SELECT
    DATE '2023-01-12' AS start_date,
    DATE '2023-07-12' AS anchor_date
),

-- 1) 标签表：地址 -> entity
lbl0 AS (
  SELECT
    LOWER(address) AS address,
    NULLIF(TRIM(entity_id_prelim), '') AS entity_id,
    NULLIF(TRIM(name), '') AS entity_name,
    NULLIF(TRIM(primary_label), '') AS primary_label
  FROM `eth_work.entity_map_from_combinedalllabels_prelim`
  WHERE address IS NOT NULL
),

-- 同一地址若重复，保留一条
lbl1 AS (
  SELECT *
  FROM lbl0
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY address
    ORDER BY entity_id, entity_name, primary_label
  ) = 1
),

-- 2) anchor 日（2023-07-12）地址级余额
base AS (
  SELECT
    LOWER(address) AS address,
    CAST(eth_balance_asof_20230712 AS BIGNUMERIC) AS balance_eth
  FROM `eth_work.base_balance_asof_20230712_v2`
  WHERE CAST(eth_balance_asof_20230712 AS BIGNUMERIC) > 0
),

-- 3) 给 anchor 地址打标签，并标记需要从 entity-HHI 中剔除的系统型地址
base_labeled AS (
  SELECT
    b.address,
    b.balance_eth,
    l.entity_id,
    l.entity_name,
    l.primary_label,

    CASE
      WHEN b.address = '0x00000000219ab540356cbb839cbe05303d7705fa' THEN 1  -- Beacon Deposit Contract

      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%beacon deposit contract%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%withdrawals manager stub%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%wrapped ether%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%binance-peg tokens%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%active pool%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%stability pool%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%ceth token%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%steth%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%curve.fi: eth/steth pool%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%execution layer rewards vault%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%collateral eth%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%old contract%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%diamond proxy%' THEN 1
      ELSE 0
    END AS exclude_from_entity_hhi,

    COALESCE(l.entity_id, CONCAT('addr:', b.address)) AS entity_key
  FROM base AS b
  LEFT JOIN lbl1 AS l
    ON b.address = l.address
),

-- 4) anchor 日保留样本
base_kept AS (
  SELECT
    address,
    balance_eth,
    entity_key
  FROM base_labeled
  WHERE exclude_from_entity_hhi = 0
),

-- 5) anchor 日 entity 级余额
anchor_entity AS (
  SELECT
    entity_key,
    SUM(balance_eth) AS anchor_balance_eth
  FROM base_kept
  GROUP BY entity_key
),

-- 6) 日度地址级净变动（全样本，不是 unlabeled）
delta0 AS (
  SELECT
    DATE(date) AS event_date,
    LOWER(address) AS address,
    CAST(net_delta_eth AS BIGNUMERIC) AS delta_eth
  FROM `eth_work.delta_daily_20230112_20230712`
  WHERE DATE(date) BETWEEN (SELECT start_date FROM params) AND (SELECT anchor_date FROM params)
    AND CAST(net_delta_eth AS BIGNUMERIC) != 0
),

-- 7) 给 delta 地址打标签，并应用同样的排除规则
delta_labeled AS (
  SELECT
    d.event_date,
    d.address,
    d.delta_eth,
    l.entity_id,
    l.entity_name,
    l.primary_label,

    CASE
      WHEN d.address = '0x00000000219ab540356cbb839cbe05303d7705fa' THEN 1

      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%beacon deposit contract%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%withdrawals manager stub%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%wrapped ether%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%binance-peg tokens%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%active pool%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%stability pool%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%ceth token%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%steth%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%curve.fi: eth/steth pool%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%execution layer rewards vault%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%collateral eth%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%old contract%' THEN 1
      WHEN LOWER(COALESCE(l.entity_name, '')) LIKE '%diamond proxy%' THEN 1
      ELSE 0
    END AS exclude_from_entity_hhi,

    COALESCE(l.entity_id, CONCAT('addr:', d.address)) AS entity_key
  FROM delta0 AS d
  LEFT JOIN lbl1 AS l
    ON d.address = l.address
),

-- 8) 保留样本下，聚合到 entity-date
delta_entity_daily AS (
  SELECT
    event_date,
    entity_key,
    SUM(delta_eth) AS delta_eth
  FROM delta_labeled
  WHERE exclude_from_entity_hhi = 0
  GROUP BY event_date, entity_key
),

-- 9) 对每个 entity-event 计算该事件日“之后”的累计变动
--    这样可从 2023-07-12 的 anchor 余额向前倒推
entity_event_panel AS (
  SELECT
    d.entity_key,
    d.event_date,
    d.delta_eth,
    COALESCE(a.anchor_balance_eth, CAST(0 AS BIGNUMERIC)) AS anchor_balance_eth,

    COALESCE(
      SUM(d.delta_eth) OVER (
        PARTITION BY d.entity_key
        ORDER BY d.event_date DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
      ),
      CAST(0 AS BIGNUMERIC)
    ) AS future_delta_after
  FROM delta_entity_daily AS d
  LEFT JOIN anchor_entity AS a
    USING (entity_key)
),

-- 10) 计算每个 event 对：
--     (i) total_eth
--     (ii) sum of squares
--     (iii) n_entities
--     的单日变化贡献
entity_event_effects AS (
  SELECT
    entity_key,
    event_date,
    delta_eth,

    -- 事件日收盘后的余额 B_t
    (anchor_balance_eth - future_delta_after) AS post_balance_eth,

    -- 事件日前一日收盘余额 B_{t-1} = B_t - delta_t
    (anchor_balance_eth - future_delta_after - delta_eth) AS pre_balance_eth
  FROM entity_event_panel
),

events_agg AS (
  SELECT
    event_date,

    -- total_eth_t - total_eth_{t-1}
    SUM(delta_eth) AS delta_total_eth,

    -- sumsq_t - sumsq_{t-1}
    SUM(
      POW(CAST(post_balance_eth AS FLOAT64), 2)
      - POW(CAST(pre_balance_eth  AS FLOAT64), 2)
    ) AS delta_total_sq,

    -- n_t - n_{t-1}
    SUM(
      CAST(post_balance_eth > 0 AS INT64)
      - CAST(pre_balance_eth  > 0 AS INT64)
    ) AS delta_n_entities
  FROM entity_event_effects
  GROUP BY event_date
),

-- 11) anchor 日总量
anchor_totals AS (
  SELECT
    COUNTIF(anchor_balance_eth > 0) AS anchor_n_entities,
    SUM(anchor_balance_eth) AS anchor_total_eth,
    SUM(POW(CAST(anchor_balance_eth AS FLOAT64), 2)) AS anchor_total_sq
  FROM anchor_entity
),

-- 12) 完整日历
standard_calendar AS (
  SELECT day AS date
  FROM UNNEST(
    GENERATE_DATE_ARRAY(
      (SELECT start_date FROM params),
      (SELECT anchor_date FROM params)
    )
  ) AS day
),

-- 13) 从 2023-07-12 向前倒推整条路径
path_rebuilt AS (
  SELECT
    c.date,

    a.anchor_n_entities
      - COALESCE(
          SUM(COALESCE(e.delta_n_entities, 0)) OVER (
            ORDER BY c.date DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
          ),
          0
        ) AS n_entities,

    a.anchor_total_eth
      - COALESCE(
          SUM(COALESCE(e.delta_total_eth, CAST(0 AS BIGNUMERIC))) OVER (
            ORDER BY c.date DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
          ),
          CAST(0 AS BIGNUMERIC)
        ) AS total_eth,

    a.anchor_total_sq
      - COALESCE(
          SUM(COALESCE(e.delta_total_sq, 0.0)) OVER (
            ORDER BY c.date DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
          ),
          0.0
        ) AS total_sq

  FROM standard_calendar AS c
  LEFT JOIN events_agg AS e
    ON c.date = e.event_date
  CROSS JOIN anchor_totals AS a
)

-- 14) 最终 HHI
SELECT
  date,
  n_entities,
  total_eth,
  SAFE_DIVIDE(total_sq, POW(CAST(total_eth AS FLOAT64), 2)) AS hhi_raw,
  SAFE_DIVIDE(total_sq, POW(CAST(total_eth AS FLOAT64), 2)) * 10000 AS hhi_10000_scale
FROM path_rebuilt
ORDER BY date;
