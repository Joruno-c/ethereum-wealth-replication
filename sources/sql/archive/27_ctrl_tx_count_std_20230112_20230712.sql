CREATE TABLE `eth_work.ctrl_tx_count_std_20230112_20230712` AS
SELECT
  DATE(block_timestamp) AS date,
  COUNT(*) AS tx_count
FROM `bigquery-public-data.crypto_ethereum.transactions`
WHERE DATE(block_timestamp) BETWEEN DATE '2023-01-12' AND DATE '2023-07-12'
  AND receipt_status = 1
GROUP BY date
ORDER BY date;
