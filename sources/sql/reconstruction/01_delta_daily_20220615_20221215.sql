-- Illustrative Merge adaptation of the Shanghai query. See recovered step 10 for the study workflow.
CREATE TABLE `eth_work.delta_daily_20220615_20221215` AS
WITH transfers AS (
  SELECT
    DATE(b.timestamp) AS date,
    LOWER(t.from_address) AS address,
    -CAST(t.value AS BIGNUMERIC) / 1e18 AS delta_eth
  FROM `bigquery-public-data.crypto_ethereum.traces` AS t
  JOIN `bigquery-public-data.crypto_ethereum.blocks` AS b
    ON t.block_number = b.number
  WHERE DATE(b.timestamp) BETWEEN '2022-06-15' AND '2022-12-15'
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
  WHERE DATE(b.timestamp) BETWEEN '2022-06-15' AND '2022-12-15'
    AND t.value > 0
    AND t.to_address IS NOT NULL
)

SELECT
  date,
  address,
  SUM(delta_eth) AS net_delta_eth
FROM transfers
GROUP BY date, address;
