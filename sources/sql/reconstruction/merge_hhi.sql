-- Use recovered step 11 for the study HHI.
-- Illustrative Merge HHI from positive balances. The archived alternative
-- tail series and HHI agree on their counts. This alone cannot establish
-- equality of the underlying balances.
WITH daily AS (
  SELECT day AS date, CAST(entity_balance_eth AS FLOAT64) AS balance
  FROM `eth_work.entity_balance_intervals_clean_20220615_20221215_addv1`
  CROSS JOIN UNNEST(GENERATE_DATE_ARRAY(start_date, end_date)) AS day
  WHERE entity_balance_eth > 0
)
SELECT date, COUNT(*) AS n_entities, SUM(balance) AS total_entity_eth,
       SAFE_DIVIDE(SUM(POW(balance, 2)), POW(SUM(balance), 2)) AS hhi_entity_clean
FROM daily
GROUP BY date
ORDER BY date;
