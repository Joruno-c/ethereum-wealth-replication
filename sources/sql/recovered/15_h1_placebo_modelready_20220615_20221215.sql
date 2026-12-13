CREATE TABLE `eth_work.h1_placebo_modelready_20220615_20221215` AS
SELECT
  h.date,
  h.n_entities,
  h.total_entity_eth,
  h.hhi_entity_clean,
  a.active_addr_cnt,
  t.tx_count,
  s.deposit_eth,
  s.withdrawal_eth,
  s.net_staking_flow
FROM `eth_work.hhi_daily_20220615_20221215_entity_clean_final` h
LEFT JOIN `eth_work.ctrl_active_addr_std_20220615_20221215` a
  USING (date)
LEFT JOIN `eth_work.ctrl_tx_count_std_20220615_20221215` t
  USING (date)
LEFT JOIN `eth_work.ctrl_net_staking_flow_20220615_20221215` s
  USING (date)
ORDER BY h.date;
