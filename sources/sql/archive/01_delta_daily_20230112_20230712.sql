CREATE TABLE `eth_work.delta_daily_20230112_20230712` AS
WITH transfers AS (
  SELECT
    DATE(b.timestamp) AS date,
    LOWER(t.from_address) AS address,
    -CAST(t.value AS BIGNUMERIC) / 1e18 AS delta_eth
  FROM `bigquery-public-data.crypto_ethereum.traces` AS t
  JOIN `bigquery-public-data.crypto_ethereum.blocks` AS b
    ON t.block_number = b.number
  WHERE DATE(b.timestamp) BETWEEN '2023-01-12' AND '2023-07-12'
    AND t.value > 0
    AND t.from_address IS NOT NULL

  UNION ALL

  SELECT
    DATE(b.timestamp) AS date,
    LOWER(t.to_address) AS address,
    CAST(t.value AS BIGNUMERIC) / 1e18 AS delta_eth
  FROM `bigquery-public-data.crypto_ethereum.traces` AS t
  JOIN `bigquery-public-data.crypto_ethereum.blocks` AS b
    ON t.block_number = b.number
  WHERE DATE(b.timestamp) BETWEEN '2023-01-12' AND '2023-07-12'
    AND t.value > 0
    AND t.to_address IS NOT NULL
)

SELECT
  date,
  address,
  SUM(delta_eth) AS net_delta_eth
FROM transfers
GROUP BY date, address;
