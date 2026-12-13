CREATE TABLE `eth_work.ctrl_net_staking_flow_20230112_20230712` AS
WITH calendar AS (
  SELECT day AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2023-01-12', DATE '2023-07-12')) AS day
),

deposits AS (
  SELECT
    DATE(block_timestamp) AS date,
    SUM(CAST(value AS BIGNUMERIC)) / 1000000000000000000 AS deposit_eth
  FROM `bigquery-public-data.crypto_ethereum.transactions`
  WHERE DATE(block_timestamp) BETWEEN DATE '2023-01-12' AND DATE '2023-07-12'
    AND receipt_status = 1
    AND LOWER(to_address) = '0x00000000219ab540356cbb839cbe05303d7705fa'
  GROUP BY date
),

withdrawals AS (
  SELECT
    DATE(b.block_timestamp) AS date,
    SUM(CAST(w.amount_lossless AS BIGNUMERIC)) / 1000000000 AS withdrawal_eth
  FROM `bigquery-public-data.goog_blockchain_ethereum_mainnet_us.blocks` AS b
  CROSS JOIN UNNEST(b.withdrawals) AS w
  WHERE DATE(b.block_timestamp) BETWEEN DATE '2023-01-12' AND DATE '2023-07-12'
  GROUP BY date
)

SELECT
  c.date,
  COALESCE(d.deposit_eth, 0) AS deposit_eth,
  COALESCE(w.withdrawal_eth, 0) AS withdrawal_eth,
  COALESCE(d.deposit_eth, 0) - COALESCE(w.withdrawal_eth, 0) AS net_staking_flow
FROM calendar c
LEFT JOIN deposits d USING(date)
LEFT JOIN withdrawals w USING(date)
ORDER BY c.date;
