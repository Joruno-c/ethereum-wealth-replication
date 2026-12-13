-- Illustrative exact-rank query for the archive's Hill variables.
-- The final v2 query and its input snapshots are unavailable.
-- This query can be very expensive. Restrict dates for a small audit.
-- Use the appropriate input distribution and dates for each event.
WITH daily AS (
  SELECT day AS date, CAST(entity_balance_eth AS FLOAT64) AS balance
  FROM `eth_work.entity_balance_intervals_clean_20230112_20230712`
  CROSS JOIN UNNEST(GENERATE_DATE_ARRAY(
    GREATEST(start_date, DATE '2023-01-12'),
    LEAST(end_date, DATE '2023-07-12')
  )) AS day
  WHERE entity_balance_eth > 0
),
ranked AS (
  SELECT date, balance,
         COUNT(*) OVER (PARTITION BY date) AS n,
         ROW_NUMBER() OVER (PARTITION BY date ORDER BY balance DESC) AS rn
  FROM daily
),
tails AS (
  SELECT date, n, pct, balance
  FROM ranked
  CROSS JOIN UNNEST([5, 10]) AS pct
  WHERE rn <= CAST(CEIL(n * pct / 100.0) AS INT64)
),
stats AS (
  SELECT date, n, pct, COUNT(*) AS k, MIN(balance) AS xmin,
         SUM(LOG(balance)) AS sumlog
  FROM tails
  GROUP BY date, n, pct
)
SELECT date, n AS n_entities_positive, pct AS tail_pct, k, xmin,
       SAFE_DIVIDE(sumlog - k * LOG(xmin), k) AS hill_xi,
       SAFE_DIVIDE(k, sumlog - k * LOG(xmin)) AS pareto_alpha
FROM stats
ORDER BY date, tail_pct;
