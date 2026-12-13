CREATE TABLE `eth_work.entity_daily_balance_h2_3dates_v1` AS
SELECT
  date,
  entity_id,
  CAST(entity_balance_eth AS FLOAT64) AS entity_balance_eth
FROM `eth_work.entity_daily_balance_clean_20230112_20230712_v2`
WHERE entity_balance_eth > 0
  AND date IN (
    DATE '2023-04-11',
    DATE '2023-04-12',
    DATE '2023-07-12'
  );
