CREATE TABLE `eth_work.hhi_daily_20220615_20221215_entity_clean_final` AS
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

anchor_entity AS (
  SELECT
    entity_id,
    ANY_VALUE(entity_name_final) AS entity_name,
    ANY_VALUE(primary_label_final) AS primary_label,
    SUM(anchor_balance_eth) AS anchor_balance_eth
  FROM clean_addresses
  GROUP BY entity_id
),

delta_entity_day AS (
  SELECT
    d.event_date,
    c.entity_id,
    SUM(d.delta_eth) AS delta_eth
  FROM delta_raw d
  JOIN clean_addresses c
    ON d.address = c.address
  GROUP BY d.event_date, c.entity_id
),

entity_universe AS (
  SELECT
    entity_id,
    entity_name,
    primary_label,
    anchor_balance_eth
  FROM anchor_entity
),

entity_total_delta AS (
  SELECT
    entity_id,
    SUM(delta_eth) AS total_delta_eth
  FROM delta_entity_day
  GROUP BY entity_id
),

entity_event_intervals AS (
  SELECT
    d.entity_id,
    u.entity_name,
    u.primary_label,
    d.event_date AS start_date,
    COALESCE(
      DATE_SUB(
        LEAD(d.event_date) OVER (PARTITION BY d.entity_id ORDER BY d.event_date),
        INTERVAL 1 DAY
      ),
      (SELECT anchor_date FROM params)
    ) AS end_date,
    u.anchor_balance_eth
      - (
          COALESCE(t.total_delta_eth, CAST(0 AS BIGNUMERIC))
          - SUM(d.delta_eth) OVER (
              PARTITION BY d.entity_id
              ORDER BY d.event_date
              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
            )
        ) AS entity_balance_eth
  FROM delta_entity_day d
  JOIN entity_universe u
    USING (entity_id)
  LEFT JOIN entity_total_delta t
    USING (entity_id)
),

entity_pre_first_interval AS (
  SELECT
    d.entity_id,
    ANY_VALUE(u.entity_name) AS entity_name,
    ANY_VALUE(u.primary_label) AS primary_label,
    (SELECT start_date FROM params) AS start_date,
    DATE_SUB(MIN(d.event_date), INTERVAL 1 DAY) AS end_date,
    ANY_VALUE(u.anchor_balance_eth)
      - COALESCE(ANY_VALUE(t.total_delta_eth), CAST(0 AS BIGNUMERIC)) AS entity_balance_eth
  FROM delta_entity_day d
  JOIN entity_universe u
    USING (entity_id)
  LEFT JOIN entity_total_delta t
    USING (entity_id)
  GROUP BY d.entity_id
  HAVING end_date >= (SELECT start_date FROM params)
),

entity_no_event_interval AS (
  SELECT
    u.entity_id,
    u.entity_name,
    u.primary_label,
    (SELECT start_date FROM params) AS start_date,
    (SELECT anchor_date FROM params) AS end_date,
    u.anchor_balance_eth AS entity_balance_eth
  FROM entity_universe u
  LEFT JOIN entity_total_delta t
    USING (entity_id)
  WHERE t.entity_id IS NULL
),

entity_intervals AS (
  SELECT * FROM entity_event_intervals
  UNION ALL
  SELECT * FROM entity_pre_first_interval
  UNION ALL
  SELECT * FROM entity_no_event_interval
),

daily_entity AS (
  SELECT
    day AS date,
    ei.entity_id,
    CAST(ei.entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM entity_intervals AS ei
  CROSS JOIN UNNEST(GENERATE_DATE_ARRAY(ei.start_date, ei.end_date)) AS day
  WHERE ei.entity_balance_eth > 0
    AND ei.start_date <= ei.end_date
),

daily_totals AS (
  SELECT
    date,
    COUNT(*) AS n_entities,
    SUM(entity_balance_eth) AS total_entity_eth
  FROM daily_entity
  GROUP BY date
)

SELECT
  de.date,
  dt.n_entities,
  dt.total_entity_eth,
  SUM(POW(SAFE_DIVIDE(de.entity_balance_eth, dt.total_entity_eth), 2)) AS hhi_entity_clean
FROM daily_entity de
JOIN daily_totals dt
  USING (date)
GROUP BY de.date, dt.n_entities, dt.total_entity_eth
ORDER BY de.date;
