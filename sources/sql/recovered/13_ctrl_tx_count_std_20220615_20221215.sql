CREATE TABLE `eth_work.ctrl_tx_count_std_20220615_20221215` AS
SELECT
  DATE(block_timestamp) AS date,
  COUNT(*) AS tx_count
FROM `bigquery-public-data.crypto_ethereum.transactions`
WHERE DATE(block_timestamp) BETWEEN DATE '2022-06-15' AND DATE '2022-12-15'
  AND receipt_status = 1
GROUP BY date
ORDER BY date;
