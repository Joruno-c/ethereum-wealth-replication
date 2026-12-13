WITH
periods AS (
  SELECT 'pre_7d' AS period, DATE '2022-09-08' AS start_date, DATE '2022-09-14' AS end_date
  UNION ALL
SELECT 'post_7d' AS period, DATE '2022-09-16' AS start_date, DATE '2022-09-22' AS end_date
),
period_days AS (
  SELECT period, day AS date
  FROM periods,
  UNNEST(GENERATE_DATE_ARRAY(start_date, end_date)) AS day
),
balances AS (
  SELECT
    p.period,
    CAST(i.entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_balance_intervals_clean_20220615_20221215_addv1` AS i
  JOIN period_days p
    ON p.date BETWEEN i.start_date AND i.end_date
  WHERE i.entity_balance_eth > 0
),
stats AS (
  SELECT
    MIN(LOG(entity_balance_eth)) AS min_log_balance,
    MAX(LOG(entity_balance_eth)) AS max_log_balance
  FROM balances
),
binned AS (
  SELECT
    period,
    LEAST(180 - 1, GREATEST(0,
      CAST(FLOOR(
        (LOG(entity_balance_eth) - min_log_balance)
        / NULLIF(max_log_balance - min_log_balance, 0)
        * 180
      ) AS INT64)
    )) AS bin_id,
    COUNT(*) AS n
  FROM balances
  CROSS JOIN stats
  GROUP BY 1, 2
),
totals AS (
  SELECT period, SUM(n) AS total_n
  FROM binned
  GROUP BY 1
)
SELECT
  b.period,
  b.bin_id,
  s.min_log_balance
    + (b.bin_id + 0.5) * (s.max_log_balance - s.min_log_balance) / 180 AS log_balance_mid,
  b.n AS bin_count,
  SUM(b.n) OVER (
    PARTITION BY b.period
    ORDER BY b.bin_id DESC
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS ccdf_count,
  SAFE_DIVIDE(
    SUM(b.n) OVER (
      PARTITION BY b.period
      ORDER BY b.bin_id DESC
      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ),
    t.total_n
  ) AS ccdf
FROM binned b
JOIN totals t
  USING (period)
CROSS JOIN stats s
ORDER BY period, bin_id;
