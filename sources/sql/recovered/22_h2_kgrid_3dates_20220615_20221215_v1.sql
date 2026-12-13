CREATE TABLE `eth_work.h2_kgrid_3dates_20220615_20221215_v1` AS
WITH base AS (
  SELECT date, entity_id, CAST(entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_daily_balance_clean_20220615_20221215_v2`
  WHERE entity_balance_eth > 0
    AND date IN (DATE '2022-09-14', DATE '2022-09-15', DATE '2022-12-15')
),
ranked AS (
  SELECT date, entity_id, entity_balance_eth, ROW_NUMBER() OVER (PARTITION BY date ORDER BY entity_balance_eth DESC, entity_id) AS rn, COUNT(*) OVER (PARTITION BY date) AS n_entities, MAX(entity_balance_eth) OVER (PARTITION BY date) AS xmax, SUM(LOG(entity_balance_eth)) OVER (PARTITION BY date ORDER BY entity_balance_eth DESC, entity_id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_sumlog
  FROM base
),
grid AS (
  SELECT ROUND(i / 10.0, 1) AS tail_pct
  FROM UNNEST(GENERATE_ARRAY(1, 150)) AS i
),
date_stats AS (
  SELECT DISTINCT date, n_entities, xmax
  FROM ranked
),
wanted_k AS (
  SELECT d.date, d.n_entities, d.xmax, g.tail_pct, GREATEST(CAST(CEIL(d.n_entities * g.tail_pct / 100.0) AS INT64), 1) AS k
  FROM date_stats d
  CROSS JOIN grid g
),
picked AS (
  SELECT w.date, w.n_entities, w.tail_pct, w.k, r.entity_balance_eth AS xmin, w.xmax, r.cum_sumlog
  FROM wanted_k w
  JOIN ranked r
    ON w.date = r.date
   AND w.k = r.rn
)
SELECT date, n_entities, tail_pct, k, xmin, xmax, SAFE_DIVIDE(k, cum_sumlog - k * LOG(xmin)) AS pareto_alpha, SAFE_DIVIDE(cum_sumlog - k * LOG(xmin), k) AS hill_xi
FROM picked
WHERE xmin IS NOT NULL
  AND cum_sumlog > k * LOG(xmin)
ORDER BY date, tail_pct;
