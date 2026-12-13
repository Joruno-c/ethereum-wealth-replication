CREATE TABLE `eth_work.delta_post_20230712_total` AS
WITH transfers AS (
  SELECT
    LOWER(t.from_address) AS address,
    -CAST(t.value AS BIGNUMERIC) / 1e18 AS delta_eth
  FROM `bigquery-public-data.crypto_ethereum.traces` AS t
  WHERE DATE(t.block_timestamp) BETWEEN '2023-07-13' AND CURRENT_DATE("UTC")
    AND t.value > 0
    AND t.from_address IS NOT NULL
    AND t.status = 1
    AND t.trace_type = 'call'
    AND t.call_type = 'call'

  UNION ALL

  SELECT
    LOWER(t.to_address) AS address,
    CAST(t.value AS BIGNUMERIC) / 1e18 AS delta_eth
  FROM `bigquery-public-data.crypto_ethereum.traces` AS t
  WHERE DATE(t.block_timestamp) BETWEEN '2023-07-13' AND CURRENT_DATE("UTC")
    AND t.value > 0
    AND t.to_address IS NOT NULL
    AND t.status = 1
    AND t.trace_type = 'call'
    AND t.call_type = 'call'
)

SELECT
  address,
  SUM(delta_eth) AS delta_post_eth
FROM transfers
GROUP BY address;
