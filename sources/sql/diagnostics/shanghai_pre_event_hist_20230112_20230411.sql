WITH
calendar AS (
  SELECT day AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2023-01-12', DATE '2023-04-11')) AS day
),
balances AS (
  SELECT
    CAST(i.entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_balance_intervals_clean_20230112_20230712` AS i
  JOIN calendar c
    ON c.date BETWEEN i.start_date AND i.end_date
  WHERE i.entity_balance_eth > 0
),
stats AS (
  SELECT
    MIN(LOG(entity_balance_eth)) AS min_log_balance,
    MAX(LOG(entity_balance_eth)) AS max_log_balance,
    COUNT(*) AS total_n
  FROM balances
),
binned AS (
  SELECT
    LEAST(600 - 1, GREATEST(0,
      CAST(FLOOR(
        (LOG(entity_balance_eth) - min_log_balance)
        / NULLIF(max_log_balance - min_log_balance, 0)
        * 600
      ) AS INT64)
    )) AS bin_id,
    COUNT(*) AS n
  FROM balances
  CROSS JOIN stats
  GROUP BY 1
)
SELECT
  b.bin_id,
  s.total_n,
  s.min_log_balance
    + (b.bin_id + 0.5) * (s.max_log_balance - s.min_log_balance) / 600 AS log_balance_mid,
  b.n AS bin_count
FROM binned b
CROSS JOIN stats s
ORDER BY b.bin_id;
