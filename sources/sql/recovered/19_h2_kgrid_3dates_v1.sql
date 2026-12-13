CREATE TABLE `eth_work.h2_kgrid_3dates_v1` AS
WITH base AS (
  SELECT
    date,
    entity_id,
    entity_balance_eth
  FROM `eth_work.entity_daily_balance_h2_3dates_v1`
  WHERE entity_balance_eth > 0
),

ranked AS (
  SELECT
    date,
    entity_id,
    entity_balance_eth,
    ROW_NUMBER() OVER (
      PARTITION BY date
      ORDER BY entity_balance_eth DESC, entity_id
    ) AS rn,
    COUNT(*) OVER (
      PARTITION BY date
    ) AS n_entities,
    SUM(LOG(entity_balance_eth)) OVER (
      PARTITION BY date
      ORDER BY entity_balance_eth DESC, entity_id
      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumlog_topk,
    MAX(entity_balance_eth) OVER (
      PARTITION BY date
    ) AS xmax
  FROM base
),

grid AS (
  SELECT
    step / 1000.0 AS tail_share
  FROM UNNEST(GENERATE_ARRAY(1, 150)) AS step
),

wanted_k AS (
  SELECT DISTINCT
    r.date,
    r.n_entities,
    g.tail_share,
    GREATEST(CAST(CEIL(r.n_entities * g.tail_share) AS INT64), 1) AS k
  FROM (
    SELECT DISTINCT date, n_entities
    FROM ranked
  ) r
  CROSS JOIN grid g
),

picked AS (
  SELECT
    w.date,
    w.n_entities,
    w.tail_share,
    w.k,
    r.entity_balance_eth AS xmin,
    r.cumlog_topk AS sumlog_topk,
    r.xmax
  FROM wanted_k w
  JOIN ranked r
    ON w.date = r.date
   AND w.k = r.rn
)

SELECT
  date,
  n_entities,
  ROUND(tail_share * 100, 1) AS tail_pct,
  k,
  xmin,
  xmax,
  SAFE_DIVIDE(k, sumlog_topk - k * LOG(xmin)) AS pareto_alpha,
  SAFE_DIVIDE(sumlog_topk - k * LOG(xmin), k) AS hill_xi
FROM picked
WHERE xmin IS NOT NULL
  AND sumlog_topk > k * LOG(xmin)
ORDER BY date, tail_pct;
