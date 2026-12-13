-- Illustrative Merge adaptation of the Shanghai query. See recovered step 12 for the study workflow.
CREATE TABLE `eth_work.ctrl_active_addr_std_20220615_20221215` AS
WITH addr_side AS (
  SELECT
    DATE(block_timestamp) AS date,
    LOWER(from_address) AS address
  FROM `bigquery-public-data.crypto_ethereum.transactions`
  WHERE DATE(block_timestamp) BETWEEN DATE '2022-06-15' AND DATE '2022-12-15'
    AND receipt_status = 1
    AND from_address IS NOT NULL

  UNION ALL

  SELECT
    DATE(block_timestamp) AS date,
    LOWER(to_address) AS address
  FROM `bigquery-public-data.crypto_ethereum.transactions`
  WHERE DATE(block_timestamp) BETWEEN DATE '2022-06-15' AND DATE '2022-12-15'
    AND receipt_status = 1
    AND to_address IS NOT NULL
)
SELECT
  date,
  COUNT(DISTINCT address) AS active_addr_cnt
FROM addr_side
GROUP BY date
ORDER BY date;
