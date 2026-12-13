"""Original daily grid generator with project-specific identifiers removed.

The project also used export_single_cutoff.py to call the same generator once
per cutoff, with the percentage parsed as a float. Keep both variants.
"""
CUTS = (*range(1, 11), 12, 15)


def pct_label(p):
    return str(p).replace(".", "_")


def generate_daily_cutoff_query(interval_table, start_date, end_date, cutoffs):
    threshold_defs = []
    agg_defs = []
    selects = []
    for p in cutoffs:
        lbl = pct_label(p)
        q_index = int(round(1000 * (1 - p / 100.0)))
        xmin = f"xmin_{lbl}"
        sumlog = f"sumlog_{lbl}"
        sumbal = f"sumbal_{lbl}"
        kcol = f"k_{lbl}"
        threshold_defs.append(
            f"quants[OFFSET({q_index})] AS {xmin}"
        )
        agg_defs.extend([
            f"ANY_VALUE(t.{xmin}) AS {xmin}",
            f"COUNTIF(entity_balance_eth >= t.{xmin}) AS {kcol}",
            f"SUM(IF(entity_balance_eth >= t.{xmin}, LOG(entity_balance_eth), NULL)) AS {sumlog}",
            f"SUM(IF(entity_balance_eth >= t.{xmin}, entity_balance_eth, 0)) AS {sumbal}",
        ])
        selects.append(
            "SELECT\n"
            "  date,\n"
            f"  {p} AS tail_pct,\n"
            "  n_entities_positive,\n"
            "  total_eth,\n"
            "  max_entity_balance_eth,\n"
            f"  {kcol} AS k,\n"
            f"  {xmin} AS xmin,\n"
            f"  SAFE_DIVIDE({kcol}, {sumlog} - {kcol} * LOG({xmin})) AS pareto_alpha,\n"
            f"  SAFE_DIVIDE({sumlog} - {kcol} * LOG({xmin}), {kcol}) AS hill_xi,\n"
            f"  SAFE_DIVIDE({sumbal}, total_eth) AS top_share\n"
            "FROM daily_stats"
        )
    threshold_defs_sql = ",\n    ".join(threshold_defs)
    agg_defs_sql = ",\n    ".join(agg_defs)
    union_sql = "\nUNION ALL\n".join(selects)
    return f"""
WITH
calendar AS (
  SELECT day AS date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '{start_date}', DATE '{end_date}')) AS day
),
daily_entity_balances AS (
  SELECT
    c.date,
    CAST(i.entity_balance_eth AS FLOAT64) AS entity_balance_eth
  FROM `eth_work.{interval_table}` AS i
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
    {threshold_defs_sql}
  FROM daily_base
),
daily_stats AS (
  SELECT
    b.date,
    ANY_VALUE(t.n_entities_positive) AS n_entities_positive,
    ANY_VALUE(t.total_eth) AS total_eth,
    ANY_VALUE(t.max_entity_balance_eth) AS max_entity_balance_eth,
    {agg_defs_sql}
  FROM daily_entity_balances b
  JOIN thresholds t
    USING (date)
  GROUP BY b.date
)
{union_sql}
ORDER BY date, tail_pct
""".strip()


def shanghai(cutoffs):
    return generate_daily_cutoff_query(
        "entity_balance_intervals_clean_20230112_20230712",
        "2023-01-12", "2023-07-12", cutoffs
    )


def single_cutoffs():
    for pct in CUTS:
        yield f"h2_daily_cutoff_{pct}pct", shanghai([float(pct)])
