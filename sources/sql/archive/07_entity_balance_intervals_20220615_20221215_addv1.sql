CREATE TABLE `eth_work.entity_balance_intervals_clean_20220615_20221215_addv1`
CLUSTER BY entity_id
AS
WITH
params AS (
  SELECT
    DATE '2022-06-15' AS start_date,
    DATE '2022-12-15' AS anchor_date
),
anchor_raw AS (
  SELECT
    LOWER(address) AS address,
    CAST(eth_balance_asof_20221215 AS BIGNUMERIC) AS anchor_balance_eth
  FROM `eth_work.base_balance_asof_20221215_v2`
),
delta_raw AS (
  SELECT
    DATE(date) AS event_date,
    LOWER(address) AS address,
    CAST(net_delta_eth AS BIGNUMERIC) AS delta_eth
  FROM `eth_work.delta_daily_20220615_20221215`
  WHERE CAST(net_delta_eth AS BIGNUMERIC) != 0
),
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
address_universe AS (
  SELECT address FROM anchor_raw
  UNION DISTINCT
  SELECT address FROM delta_raw
),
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
clean_addresses AS (
  SELECT *
  FROM address_master
  WHERE exclude_from_clean_universe = 0
),
entity_anchor AS (
  SELECT
    entity_id,
    ANY_VALUE(entity_name_final) AS entity_name,
    ANY_VALUE(primary_label_final) AS primary_label,
    SUM(anchor_balance_eth) AS anchor_balance_eth
  FROM clean_addresses
  GROUP BY entity_id
),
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
entity_total_delta AS (
  SELECT
    entity_id,
    SUM(delta_eth) AS total_delta_eth
  FROM entity_delta_daily
  GROUP BY 1
),
entity_startday_delta AS (
  SELECT
    d.entity_id,
    SUM(d.delta_eth) AS delta_on_start_date
  FROM entity_delta_daily d
  CROSS JOIN params p
  WHERE d.event_date = p.start_date
  GROUP BY 1
),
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
all_points_raw AS (
  SELECT * FROM entity_start_points
  UNION ALL
  SELECT * FROM entity_event_points
),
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
