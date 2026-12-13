CREATE TABLE `eth_work.hhi_daily_20230112_20230712_entity_prelim` AS

WITH entity_map AS (
  SELECT
    LOWER(address) AS address,
    ANY_VALUE(entity_id_prelim) AS entity_id,
    ANY_VALUE(name) AS entity_name,
    ANY_VALUE(primary_label) AS primary_label
  FROM `eth_work.entity_map_from_combinedalllabels_prelim`
  WHERE address IS NOT NULL
  GROUP BY 1
),

anchor_raw AS (
  SELECT
    LOWER(JSON_VALUE(TO_JSON_STRING(t), '$.address')) AS address,
    CAST(
      COALESCE(
        JSON_VALUE(TO_JSON_STRING(t), '$.eth_balance_asof_20230712'),
        JSON_VALUE(TO_JSON_STRING(t), '$.balance_eth'),
        JSON_VALUE(TO_JSON_STRING(t), '$.eth_balance'),
        JSON_VALUE(TO_JSON_STRING(t), '$.balance'),
        JSON_VALUE(TO_JSON_STRING(t), '$.value_eth')
      ) AS BIGNUMERIC
    ) AS anchor_balance_eth
  FROM `eth_work.base_balance_asof_20230712_v2` AS t
),

anchor_entity AS (
  SELECT
    COALESCE(m.entity_id, a.address) AS entity_id,
    SUM(a.anchor_balance_eth) AS anchor_balance_eth
  FROM anchor_raw AS a
  LEFT JOIN entity_map AS m
    USING (address)
  WHERE a.anchor_balance_eth IS NOT NULL
    AND a.anchor_balance_eth > 0
  GROUP BY 1
),

delta_entity_day AS (
  SELECT
    DATE(d.date) AS date,
    COALESCE(m.entity_id, LOWER(d.address)) AS entity_id,
    SUM(CAST(d.net_delta_eth AS BIGNUMERIC)) AS delta_eth
  FROM `eth_work.delta_daily_20230112_20230712` AS d
  LEFT JOIN entity_map AS m
    ON LOWER(d.address) = m.address
  WHERE CAST(d.net_delta_eth AS BIGNUMERIC) <> 0
  GROUP BY 1, 2
),

entity_universe AS (
  SELECT entity_id FROM anchor_entity
  UNION DISTINCT
  SELECT entity_id FROM delta_entity_day
),

calendar AS (
  SELECT day AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2023-01-12', DATE '2023-07-12')) AS day
),

panel AS (
  SELECT
    c.date,
    u.entity_id,
    COALESCE(a.anchor_balance_eth, CAST(0 AS BIGNUMERIC)) AS anchor_balance_eth,
    COALESCE(d.delta_eth, CAST(0 AS BIGNUMERIC)) AS delta_eth
  FROM calendar AS c
  CROSS JOIN entity_universe AS u
  LEFT JOIN anchor_entity AS a
    USING (entity_id)
  LEFT JOIN delta_entity_day AS d
    ON d.date = c.date
   AND d.entity_id = u.entity_id
),

entity_balance_rebuilt AS (
  SELECT
    date,
    entity_id,
    anchor_balance_eth
    - COALESCE(
        SUM(delta_eth) OVER (
          PARTITION BY entity_id
          ORDER BY date DESC
          ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        ),
        CAST(0 AS BIGNUMERIC)
      ) AS entity_balance_eth
  FROM panel
),

entity_balance_filtered AS (
  SELECT
    date,
    entity_id,
    entity_balance_eth
  FROM entity_balance_rebuilt
  WHERE entity_balance_eth > 0
),

daily_totals AS (
  SELECT
    date,
    COUNT(*) AS n_entities,
    SUM(entity_balance_eth) AS total_eth
  FROM entity_balance_filtered
  GROUP BY date
)

SELECT
  f.date,
  t.n_entities,
  t.total_eth,
  SUM(
    POW(
      SAFE_DIVIDE(
        CAST(f.entity_balance_eth AS FLOAT64),
        CAST(t.total_eth AS FLOAT64)
      ),
      2
    )
  ) AS hhi_raw,
  SUM(
    POW(
      SAFE_DIVIDE(
        CAST(f.entity_balance_eth AS FLOAT64),
        CAST(t.total_eth AS FLOAT64)
      ),
      2
    )
  ) * 10000 AS hhi_10000_scale
FROM entity_balance_filtered AS f
JOIN daily_totals AS t
  USING (date)
GROUP BY
  f.date,
  t.n_entities,
  t.total_eth
ORDER BY f.date;
