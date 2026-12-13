CREATE TABLE `eth_work.entity_daily_balance_clean_20230112_20230712_v2` AS
SELECT
  d AS date,
  i.entity_id,
  i.entity_name,
  i.primary_label,
  CAST(i.entity_balance_eth AS FLOAT64) AS entity_balance_eth
FROM `eth_work.entity_balance_intervals_clean_20230112_20230712` AS i
CROSS JOIN UNNEST(GENERATE_DATE_ARRAY(i.start_date, i.end_date)) AS d
WHERE i.entity_balance_eth > 0
  AND d BETWEEN DATE '2023-01-12' AND DATE '2023-07-12';
