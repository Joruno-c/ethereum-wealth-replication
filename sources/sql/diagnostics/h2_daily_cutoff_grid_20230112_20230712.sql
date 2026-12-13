WITH
calendar AS (
  SELECT day AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2023-01-12', DATE '2023-07-12')) AS day
),
daily_entity_balances AS (
  SELECT
    c.date,
    CAST(i.entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_balance_intervals_clean_20230112_20230712` AS i
  JOIN calendar AS c
    ON c.date BETWEEN i.start_date AND i.end_date
  WHERE i.entity_balance_eth > 0
),
daily_base AS (
  SELECT
    date,
    COUNT(*) AS n_entities_positive,
    SUM(entity_balance_eth) AS total_eth,
    MAX(entity_balance_eth) AS max_entity_balance_eth,
    APPROX_QUANTILES(entity_balance_eth, 1000) AS quants
  FROM daily_entity_balances
  GROUP BY date
),
thresholds AS (
  SELECT
    date,
    n_entities_positive,
    total_eth,
    max_entity_balance_eth,
    quants[OFFSET(990)] AS xmin_1,
    quants[OFFSET(980)] AS xmin_2,
    quants[OFFSET(970)] AS xmin_3,
    quants[OFFSET(960)] AS xmin_4,
    quants[OFFSET(950)] AS xmin_5,
    quants[OFFSET(940)] AS xmin_6,
    quants[OFFSET(930)] AS xmin_7,
    quants[OFFSET(920)] AS xmin_8,
    quants[OFFSET(910)] AS xmin_9,
    quants[OFFSET(900)] AS xmin_10,
    quants[OFFSET(880)] AS xmin_12,
    quants[OFFSET(850)] AS xmin_15
  FROM daily_base
),
daily_stats AS (
  SELECT
    b.date,
    ANY_VALUE(t.n_entities_positive) AS n_entities_positive,
    ANY_VALUE(t.total_eth) AS total_eth,
    ANY_VALUE(t.max_entity_balance_eth) AS max_entity_balance_eth,
    ANY_VALUE(t.xmin_1) AS xmin_1,
    COUNTIF(entity_balance_eth >= t.xmin_1) AS k_1,
    SUM(IF(entity_balance_eth >= t.xmin_1, LOG(entity_balance_eth), NULL)) AS sumlog_1,
    SUM(IF(entity_balance_eth >= t.xmin_1, entity_balance_eth, 0)) AS sumbal_1,
    ANY_VALUE(t.xmin_2) AS xmin_2,
    COUNTIF(entity_balance_eth >= t.xmin_2) AS k_2,
    SUM(IF(entity_balance_eth >= t.xmin_2, LOG(entity_balance_eth), NULL)) AS sumlog_2,
    SUM(IF(entity_balance_eth >= t.xmin_2, entity_balance_eth, 0)) AS sumbal_2,
    ANY_VALUE(t.xmin_3) AS xmin_3,
    COUNTIF(entity_balance_eth >= t.xmin_3) AS k_3,
    SUM(IF(entity_balance_eth >= t.xmin_3, LOG(entity_balance_eth), NULL)) AS sumlog_3,
    SUM(IF(entity_balance_eth >= t.xmin_3, entity_balance_eth, 0)) AS sumbal_3,
    ANY_VALUE(t.xmin_4) AS xmin_4,
    COUNTIF(entity_balance_eth >= t.xmin_4) AS k_4,
    SUM(IF(entity_balance_eth >= t.xmin_4, LOG(entity_balance_eth), NULL)) AS sumlog_4,
    SUM(IF(entity_balance_eth >= t.xmin_4, entity_balance_eth, 0)) AS sumbal_4,
    ANY_VALUE(t.xmin_5) AS xmin_5,
    COUNTIF(entity_balance_eth >= t.xmin_5) AS k_5,
    SUM(IF(entity_balance_eth >= t.xmin_5, LOG(entity_balance_eth), NULL)) AS sumlog_5,
    SUM(IF(entity_balance_eth >= t.xmin_5, entity_balance_eth, 0)) AS sumbal_5,
    ANY_VALUE(t.xmin_6) AS xmin_6,
    COUNTIF(entity_balance_eth >= t.xmin_6) AS k_6,
    SUM(IF(entity_balance_eth >= t.xmin_6, LOG(entity_balance_eth), NULL)) AS sumlog_6,
    SUM(IF(entity_balance_eth >= t.xmin_6, entity_balance_eth, 0)) AS sumbal_6,
    ANY_VALUE(t.xmin_7) AS xmin_7,
    COUNTIF(entity_balance_eth >= t.xmin_7) AS k_7,
    SUM(IF(entity_balance_eth >= t.xmin_7, LOG(entity_balance_eth), NULL)) AS sumlog_7,
    SUM(IF(entity_balance_eth >= t.xmin_7, entity_balance_eth, 0)) AS sumbal_7,
    ANY_VALUE(t.xmin_8) AS xmin_8,
    COUNTIF(entity_balance_eth >= t.xmin_8) AS k_8,
    SUM(IF(entity_balance_eth >= t.xmin_8, LOG(entity_balance_eth), NULL)) AS sumlog_8,
    SUM(IF(entity_balance_eth >= t.xmin_8, entity_balance_eth, 0)) AS sumbal_8,
    ANY_VALUE(t.xmin_9) AS xmin_9,
    COUNTIF(entity_balance_eth >= t.xmin_9) AS k_9,
    SUM(IF(entity_balance_eth >= t.xmin_9, LOG(entity_balance_eth), NULL)) AS sumlog_9,
    SUM(IF(entity_balance_eth >= t.xmin_9, entity_balance_eth, 0)) AS sumbal_9,
    ANY_VALUE(t.xmin_10) AS xmin_10,
    COUNTIF(entity_balance_eth >= t.xmin_10) AS k_10,
    SUM(IF(entity_balance_eth >= t.xmin_10, LOG(entity_balance_eth), NULL)) AS sumlog_10,
    SUM(IF(entity_balance_eth >= t.xmin_10, entity_balance_eth, 0)) AS sumbal_10,
    ANY_VALUE(t.xmin_12) AS xmin_12,
    COUNTIF(entity_balance_eth >= t.xmin_12) AS k_12,
    SUM(IF(entity_balance_eth >= t.xmin_12, LOG(entity_balance_eth), NULL)) AS sumlog_12,
    SUM(IF(entity_balance_eth >= t.xmin_12, entity_balance_eth, 0)) AS sumbal_12,
    ANY_VALUE(t.xmin_15) AS xmin_15,
    COUNTIF(entity_balance_eth >= t.xmin_15) AS k_15,
    SUM(IF(entity_balance_eth >= t.xmin_15, LOG(entity_balance_eth), NULL)) AS sumlog_15,
    SUM(IF(entity_balance_eth >= t.xmin_15, entity_balance_eth, 0)) AS sumbal_15
  FROM daily_entity_balances b
  JOIN thresholds t
    USING (date)
  GROUP BY b.date
)
SELECT
  date,
  1 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_1 AS k,
  xmin_1 AS xmin,
  SAFE_DIVIDE(k_1, sumlog_1 - k_1 * LOG(xmin_1)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_1 - k_1 * LOG(xmin_1), k_1) AS hill_xi,
  SAFE_DIVIDE(sumbal_1, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  2 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_2 AS k,
  xmin_2 AS xmin,
  SAFE_DIVIDE(k_2, sumlog_2 - k_2 * LOG(xmin_2)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_2 - k_2 * LOG(xmin_2), k_2) AS hill_xi,
  SAFE_DIVIDE(sumbal_2, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  3 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_3 AS k,
  xmin_3 AS xmin,
  SAFE_DIVIDE(k_3, sumlog_3 - k_3 * LOG(xmin_3)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_3 - k_3 * LOG(xmin_3), k_3) AS hill_xi,
  SAFE_DIVIDE(sumbal_3, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  4 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_4 AS k,
  xmin_4 AS xmin,
  SAFE_DIVIDE(k_4, sumlog_4 - k_4 * LOG(xmin_4)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_4 - k_4 * LOG(xmin_4), k_4) AS hill_xi,
  SAFE_DIVIDE(sumbal_4, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  5 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_5 AS k,
  xmin_5 AS xmin,
  SAFE_DIVIDE(k_5, sumlog_5 - k_5 * LOG(xmin_5)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_5 - k_5 * LOG(xmin_5), k_5) AS hill_xi,
  SAFE_DIVIDE(sumbal_5, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  6 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_6 AS k,
  xmin_6 AS xmin,
  SAFE_DIVIDE(k_6, sumlog_6 - k_6 * LOG(xmin_6)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_6 - k_6 * LOG(xmin_6), k_6) AS hill_xi,
  SAFE_DIVIDE(sumbal_6, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  7 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_7 AS k,
  xmin_7 AS xmin,
  SAFE_DIVIDE(k_7, sumlog_7 - k_7 * LOG(xmin_7)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_7 - k_7 * LOG(xmin_7), k_7) AS hill_xi,
  SAFE_DIVIDE(sumbal_7, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  8 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_8 AS k,
  xmin_8 AS xmin,
  SAFE_DIVIDE(k_8, sumlog_8 - k_8 * LOG(xmin_8)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_8 - k_8 * LOG(xmin_8), k_8) AS hill_xi,
  SAFE_DIVIDE(sumbal_8, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  9 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_9 AS k,
  xmin_9 AS xmin,
  SAFE_DIVIDE(k_9, sumlog_9 - k_9 * LOG(xmin_9)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_9 - k_9 * LOG(xmin_9), k_9) AS hill_xi,
  SAFE_DIVIDE(sumbal_9, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  10 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_10 AS k,
  xmin_10 AS xmin,
  SAFE_DIVIDE(k_10, sumlog_10 - k_10 * LOG(xmin_10)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_10 - k_10 * LOG(xmin_10), k_10) AS hill_xi,
  SAFE_DIVIDE(sumbal_10, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  12 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_12 AS k,
  xmin_12 AS xmin,
  SAFE_DIVIDE(k_12, sumlog_12 - k_12 * LOG(xmin_12)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_12 - k_12 * LOG(xmin_12), k_12) AS hill_xi,
  SAFE_DIVIDE(sumbal_12, total_eth) AS top_share
FROM daily_stats
UNION ALL
SELECT
  date,
  15 AS tail_pct,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,
  k_15 AS k,
  xmin_15 AS xmin,
  SAFE_DIVIDE(k_15, sumlog_15 - k_15 * LOG(xmin_15)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_15 - k_15 * LOG(xmin_15), k_15) AS hill_xi,
  SAFE_DIVIDE(sumbal_15, total_eth) AS top_share
FROM daily_stats
ORDER BY date, tail_pct;
