CREATE TABLE `eth_work.h2alpha_daily_entity_clean_20230112_20230712_v2` AS
WITH base AS (
  SELECT
    date,
    entity_id,
    CAST(entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_daily_balance_clean_20230112_20230712_v2`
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
    COUNT(*) OVER (PARTITION BY date) AS n_entities_positive,
    SUM(entity_balance_eth) OVER (PARTITION BY date) AS total_eth,
    MAX(entity_balance_eth) OVER (PARTITION BY date) AS max_entity_balance_eth
  FROM base
),

cutoffs AS (
  SELECT
    date,
    MAX(n_entities_positive) AS n_entities_positive,
    MAX(total_eth) AS total_eth,
    MAX(max_entity_balance_eth) AS max_entity_balance_eth,

    GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.10) AS INT64), 1) AS k_top10pct,
    GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.05) AS INT64), 1) AS k_top5pct,
    GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.01) AS INT64), 1) AS k_top1pct,
    GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.005) AS INT64), 1) AS k_top05pct,
    GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.001) AS INT64), 1) AS k_top01pct
  FROM ranked
  GROUP BY date
),

tail_stats AS (
  SELECT
    r.date,

    MAX(c.n_entities_positive) AS n_entities_positive,
    MAX(c.total_eth) AS total_eth,
    MAX(c.max_entity_balance_eth) AS max_entity_balance_eth,

    MAX(c.k_top10pct) AS k_top10pct,
    MIN(IF(r.rn <= c.k_top10pct, r.entity_balance_eth, NULL)) AS xmin_top10pct,
    SUM(IF(r.rn <= c.k_top10pct, LOG(r.entity_balance_eth), NULL)) AS sumlog_top10pct,

    MAX(c.k_top5pct) AS k_top5pct,
    MIN(IF(r.rn <= c.k_top5pct, r.entity_balance_eth, NULL)) AS xmin_top5pct,
    SUM(IF(r.rn <= c.k_top5pct, LOG(r.entity_balance_eth), NULL)) AS sumlog_top5pct,

    MAX(c.k_top1pct) AS k_top1pct,
    MIN(IF(r.rn <= c.k_top1pct, r.entity_balance_eth, NULL)) AS xmin_top1pct,
    SUM(IF(r.rn <= c.k_top1pct, LOG(r.entity_balance_eth), NULL)) AS sumlog_top1pct,

    MAX(c.k_top05pct) AS k_top05pct,
    MIN(IF(r.rn <= c.k_top05pct, r.entity_balance_eth, NULL)) AS xmin_top05pct,
    SUM(IF(r.rn <= c.k_top05pct, LOG(r.entity_balance_eth), NULL)) AS sumlog_top05pct,

    MAX(c.k_top01pct) AS k_top01pct,
    MIN(IF(r.rn <= c.k_top01pct, r.entity_balance_eth, NULL)) AS xmin_top01pct,
    SUM(IF(r.rn <= c.k_top01pct, LOG(r.entity_balance_eth), NULL)) AS sumlog_top01pct

  FROM ranked r
  JOIN cutoffs c
    ON r.date = c.date
  GROUP BY r.date
)

SELECT
  date,
  n_entities_positive,
  total_eth,
  max_entity_balance_eth,

  k_top10pct,
  xmin_top10pct,
  SAFE_DIVIDE(
    k_top10pct,
    sumlog_top10pct - k_top10pct * LOG(xmin_top10pct)
  ) AS pareto_alpha_top10pct,
  SAFE_DIVIDE(
    sumlog_top10pct - k_top10pct * LOG(xmin_top10pct),
    k_top10pct
  ) AS hill_xi_top10pct,

  k_top5pct,
  xmin_top5pct,
  SAFE_DIVIDE(
    k_top5pct,
    sumlog_top5pct - k_top5pct * LOG(xmin_top5pct)
  ) AS pareto_alpha_top5pct,
  SAFE_DIVIDE(
    sumlog_top5pct - k_top5pct * LOG(xmin_top5pct),
    k_top5pct
  ) AS hill_xi_top5pct,

  k_top1pct,
  xmin_top1pct,
  SAFE_DIVIDE(
    k_top1pct,
    sumlog_top1pct - k_top1pct * LOG(xmin_top1pct)
  ) AS pareto_alpha_top1pct,
  SAFE_DIVIDE(
    sumlog_top1pct - k_top1pct * LOG(xmin_top1pct),
    k_top1pct
  ) AS hill_xi_top1pct,

  k_top05pct,
  xmin_top05pct,
  SAFE_DIVIDE(
    k_top05pct,
    sumlog_top05pct - k_top05pct * LOG(xmin_top05pct)
  ) AS pareto_alpha_top05pct,
  SAFE_DIVIDE(
    sumlog_top05pct - k_top05pct * LOG(xmin_top05pct),
    k_top05pct
  ) AS hill_xi_top05pct,

  k_top01pct,
  xmin_top01pct,
  SAFE_DIVIDE(
    k_top01pct,
    sumlog_top01pct - k_top01pct * LOG(xmin_top01pct)
  ) AS pareto_alpha_top01pct,
  SAFE_DIVIDE(
    sumlog_top01pct - k_top01pct * LOG(xmin_top01pct),
    k_top01pct
  ) AS hill_xi_top01pct

FROM tail_stats
ORDER BY date;
