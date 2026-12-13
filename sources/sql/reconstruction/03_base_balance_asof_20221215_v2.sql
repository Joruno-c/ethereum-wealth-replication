-- Illustrative Merge adaptation of the Shanghai query. See recovered step 09 for the study workflow.
CREATE TABLE `eth_work.base_balance_asof_20221215_v2` AS
SELECT
  LOWER(COALESCE(b.address, d.address)) AS address,
  CAST(COALESCE(b.eth_balance, 0) AS BIGNUMERIC) / 1e18 - COALESCE(d.delta_post_eth, 0) AS eth_balance_asof_20221215
FROM `bigquery-public-data.crypto_ethereum.balances` AS b
FULL OUTER JOIN `eth_work.delta_post_20221215_total` AS d
  ON LOWER(b.address) = d.address;
