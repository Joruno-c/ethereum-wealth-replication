CREATE TABLE `eth_work.hhi_entity_20230112_20230712_export` AS
SELECT
  date,
  hhi_raw AS hhi_entity,
  hhi_10000_scale AS hhi_entity_10000,
  n_entities,
  total_eth
FROM `eth_work.hhi_daily_20230112_20230712_entity_prelim`
ORDER BY date;
