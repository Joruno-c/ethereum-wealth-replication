WITH
calendar AS (
  SELECT day AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2022-06-15', DATE '2022-12-15')) AS day
),
daily_entity_balances AS (
  SELECT
    c.date,
    CAST(i.entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_balance_intervals_clean_20220615_20221215_addv1` AS i
  JOIN calendar AS c
    ON c.date BETWEEN i.start_date AND i.end_date
  WHERE i.entity_balance_eth > 0
),
daily_base AS (
  SELECT
    date,
    COUNT(*) AS n_entities_positive,
    SUM(entity_balance_eth) AS total_eth,
    APPROX_QUANTILES(entity_balance_eth, 1000) AS quants
  FROM daily_entity_balances
  GROUP BY date
),
thresholds AS (
  SELECT
    date,
    n_entities_positive,
    total_eth,
    quants[OFFSET(995)] AS xmin
  FROM daily_base
),
daily_stats AS (
  SELECT
    b.date,
    ANY_VALUE(t.n_entities_positive) AS n_entities_positive,
    ANY_VALUE(t.total_eth) AS total_eth,
    ANY_VALUE(t.xmin) AS xmin,
    COUNTIF(b.entity_balance_eth >= t.xmin) AS k,
    SUM(IF(b.entity_balance_eth >= t.xmin, b.entity_balance_eth, 0)) AS top_sum_eth,
    SUM(IF(b.entity_balance_eth >= t.xmin, POW(b.entity_balance_eth, 2), 0)) AS top_sum_sq_eth
  FROM daily_entity_balances b
  JOIN thresholds t
    USING (date)
  GROUP BY b.date
)
SELECT
  date,
  0.5 AS tail_pct,
  n_entities_positive,
  total_eth,
  k,
  xmin,
  SAFE_DIVIDE(top_sum_eth, total_eth) AS top_share,
  SAFE_DIVIDE(top_sum_sq_eth, POW(top_sum_eth, 2)) AS tail_hhi
FROM daily_stats
ORDER BY date;
