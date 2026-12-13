-- Review export for import_panels.R. Keep HHI and Hill counts separate.
SELECT
  h.date,
  h.hhi_raw AS hhi_entity,
  h.n_entities,
  a.active_addr_cnt,
  p.n_entities_positive,
  p.hill_xi_top5pct,
  p.hill_xi_top10pct
FROM `eth_work.hhi_daily_20230112_20230712_entity_clean_final` AS h
LEFT JOIN `eth_work.ctrl_active_addr_std_20230112_20230712` AS a USING (date)
LEFT JOIN `eth_work.h2alpha_daily_entity_clean_20230112_20230712_v2` AS p USING (date)
ORDER BY h.date;
