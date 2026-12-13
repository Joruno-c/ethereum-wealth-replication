CREATE TABLE `eth_work.h2alpha_daily_entity_clean_20220615_20221215_v2` AS
WITH positive_entities AS (
  SELECT date, entity_id, entity_name, primary_label, CAST(entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.entity_daily_balance_clean_20220615_20221215_v2`
  WHERE entity_balance_eth > 0
),
ranked AS (
  SELECT date, entity_id, entity_name, primary_label, entity_balance_eth, ROW_NUMBER() OVER (PARTITION BY date ORDER BY entity_balance_eth DESC, entity_id) AS rn, COUNT(*) OVER (PARTITION BY date) AS n_entities_positive, SUM(entity_balance_eth) OVER (PARTITION BY date) AS total_eth, MAX(entity_balance_eth) OVER (PARTITION BY date) AS max_entity_balance_eth, SUM(LOG(entity_balance_eth)) OVER (PARTITION BY date ORDER BY entity_balance_eth DESC, entity_id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_sumlog
  FROM positive_entities
),
cutoffs AS (
  SELECT date, MAX(n_entities_positive) AS n_entities_positive, MAX(total_eth) AS total_eth, MAX(max_entity_balance_eth) AS max_entity_balance_eth, GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.10) AS INT64), 1) AS k_top10pct, GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.05) AS INT64), 1) AS k_top5pct, GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.01) AS INT64), 1) AS k_top1pct, GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.005) AS INT64), 1) AS k_top05pct, GREATEST(CAST(CEIL(MAX(n_entities_positive) * 0.001) AS INT64), 1) AS k_top01pct
  FROM ranked
  GROUP BY date
),
metrics AS (
  SELECT c.date, c.n_entities_positive, c.total_eth, c.max_entity_balance_eth, c.k_top10pct, MAX(IF(r.rn = c.k_top10pct, r.entity_balance_eth, NULL)) AS xmin_top10pct, MAX(IF(r.rn = c.k_top10pct, r.cum_sumlog, NULL)) AS sumlog_top10pct, c.k_top5pct, MAX(IF(r.rn = c.k_top5pct, r.entity_balance_eth, NULL)) AS xmin_top5pct, MAX(IF(r.rn = c.k_top5pct, r.cum_sumlog, NULL)) AS sumlog_top5pct, c.k_top1pct, MAX(IF(r.rn = c.k_top1pct, r.entity_balance_eth, NULL)) AS xmin_top1pct, MAX(IF(r.rn = c.k_top1pct, r.cum_sumlog, NULL)) AS sumlog_top1pct, c.k_top05pct, MAX(IF(r.rn = c.k_top05pct, r.entity_balance_eth, NULL)) AS xmin_top05pct, MAX(IF(r.rn = c.k_top05pct, r.cum_sumlog, NULL)) AS sumlog_top05pct, c.k_top01pct, MAX(IF(r.rn = c.k_top01pct, r.entity_balance_eth, NULL)) AS xmin_top01pct, MAX(IF(r.rn = c.k_top01pct, r.cum_sumlog, NULL)) AS sumlog_top01pct
  FROM cutoffs c
  JOIN ranked r
    ON c.date = r.date
  GROUP BY c.date, c.n_entities_positive, c.total_eth, c.max_entity_balance_eth, c.k_top10pct, c.k_top5pct, c.k_top1pct, c.k_top05pct, c.k_top01pct
)
SELECT date, n_entities_positive, total_eth, max_entity_balance_eth, k_top10pct, xmin_top10pct, SAFE_DIVIDE(k_top10pct, sumlog_top10pct - k_top10pct * LOG(xmin_top10pct)) AS pareto_alpha_top10pct, SAFE_DIVIDE(sumlog_top10pct - k_top10pct * LOG(xmin_top10pct), k_top10pct) AS hill_xi_top10pct, k_top5pct, xmin_top5pct, SAFE_DIVIDE(k_top5pct, sumlog_top5pct - k_top5pct * LOG(xmin_top5pct)) AS pareto_alpha_top5pct, SAFE_DIVIDE(sumlog_top5pct - k_top5pct * LOG(xmin_top5pct), k_top5pct) AS hill_xi_top5pct, k_top1pct, xmin_top1pct, SAFE_DIVIDE(k_top1pct, sumlog_top1pct - k_top1pct * LOG(xmin_top1pct)) AS pareto_alpha_top1pct, SAFE_DIVIDE(sumlog_top1pct - k_top1pct * LOG(xmin_top1pct), k_top1pct) AS hill_xi_top1pct, k_top05pct, xmin_top05pct, SAFE_DIVIDE(k_top05pct, sumlog_top05pct - k_top05pct * LOG(xmin_top05pct)) AS pareto_alpha_top05pct, SAFE_DIVIDE(sumlog_top05pct - k_top05pct * LOG(xmin_top05pct), k_top05pct) AS hill_xi_top05pct, k_top01pct, xmin_top01pct, SAFE_DIVIDE(k_top01pct, sumlog_top01pct - k_top01pct * LOG(xmin_top01pct)) AS pareto_alpha_top01pct, SAFE_DIVIDE(sumlog_top01pct - k_top01pct * LOG(xmin_top01pct), k_top01pct) AS hill_xi_top01pct
FROM metrics
ORDER BY date;
