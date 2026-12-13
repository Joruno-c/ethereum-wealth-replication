CREATE TABLE `eth_work.entity_daily_balance_clean_20220615_20221215_v2` AS
WITH date_spine AS (
  SELECT d AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-06-15', DATE '2022-12-15')) AS d
),
base AS (
  SELECT LOWER(address) AS address, CAST(eth_balance_asof_20221215 AS FLOAT64) AS anchor_balance_eth
  FROM `eth_work.base_balance_asof_20221215_v2`
),
delta AS (
  SELECT date, LOWER(address) AS address, CAST(net_delta_eth AS FLOAT64) AS net_delta_eth
  FROM `eth_work.delta_daily_20220615_20221215`
),
addr_universe AS (
  SELECT address FROM base
  UNION DISTINCT
  SELECT address FROM delta
),
addr_map_raw AS (
  SELECT LOWER(address) AS address, entity_id_prelim AS entity_id, name AS entity_name, primary_label
  FROM `eth_work.entity_map_from_combinedalllabels_prelim`
),
addr_map AS (
  SELECT address, entity_id, entity_name, primary_label
  FROM (
    SELECT address, entity_id, entity_name, primary_label, ROW_NUMBER() OVER (PARTITION BY address ORDER BY CASE WHEN primary_label IS NULL THEN 1 ELSE 0 END, entity_id) AS rn
    FROM addr_map_raw
  )
  WHERE rn = 1
),
address_day AS (
  SELECT ds.date, u.address, COALESCE(b.anchor_balance_eth, 0) AS anchor_balance_eth, COALESCE(d.net_delta_eth, 0) AS net_delta_eth, COALESCE(SUM(COALESCE(d.net_delta_eth, 0)) OVER (PARTITION BY u.address ORDER BY ds.date DESC ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0) AS future_delta_eth
  FROM addr_universe u
  CROSS JOIN date_spine ds
  LEFT JOIN base b
    ON u.address = b.address
  LEFT JOIN delta d
    ON u.address = d.address
   AND ds.date = d.date
),
entity_day AS (
  SELECT ad.date, COALESCE(m.entity_id, CONCAT('addr:', ad.address)) AS entity_id, COALESCE(m.entity_name, ad.address) AS entity_name, COALESCE(m.primary_label, 'unlabeled') AS primary_label, SUM(ad.anchor_balance_eth - ad.future_delta_eth) AS entity_balance_eth
  FROM address_day ad
  LEFT JOIN addr_map m
    ON ad.address = m.address
  GROUP BY 1,2,3,4
)
SELECT date, entity_id, entity_name, primary_label, entity_balance_eth
FROM entity_day;
