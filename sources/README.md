# How the daily Ethereum panels were assembled

For the original data collection, see [BigQuery from traces to regressions](bigquery/README.md)
and [中文数据收集指南](bigquery/README.zh-CN.md). The main runner checks the SQL
on synthetic data and refits the baseline models from [historical CSVs](bigquery/HISTORY.md).
The separate R check described below uses the seven normalized daily inputs.

From the repository root, run `Rscript --vanilla sources/run.R`. This requires
R and **haven**. The offline check uses the daily aggregates in `sources/data`.
It rebuilds the model variables **before** reading the three archived Stata
files in `h12/data` for comparison. It checks the dates, every value of 43
series across the files (7,876 comparisons), and 3,648 additional rows of
diagnostic data. A mismatch stops the run. The regression code in
[`h12`](../h12) uses the archived panels directly.

The results in `outputs/sources/` include reconstructed `shanghai.csv` and
`merge.csv`, a per-column `panel_checks.csv` with maximum absolute differences
and tolerances, and `diagnostic_counts.csv` with the denominators of each
diagnostic series. The numeric checks occur in memory before CSV formatting.
They establish agreement with the model inputs. Reconstructing every historical
address balance would require snapshots that were removed during the original
BigQuery cleanup.

**Check the two event windows.** Filter `outputs/sources/panel_checks.csv`
to `column = realized_vol`. The Shanghai panel covers 182 days and each
Merge panel covers 184. Compare `max_abs_difference` with `tolerance`
for each file. To fit the reconstructed series, run
`Rscript --vanilla h12/run.R --rebuilt` from the repository root.

## Daily data and transformations

The seven small inputs were extracted from project materials independent of
the three regression panels. [extract.R](extract.R) records every source name,
column and transformation. The optional command
`Rscript --vanilla sources/extract.R "/path/to/original/data"` requires the
original directory tree. It writes new copies to `outputs/sources/reexport/`.
The reviewer run needs neither that tree nor a cloud account.

| Input under `data/` | Provenance and transformation |
| --- | --- |
| `shanghai_hhi.csv` | Final entity HHI from `hhi_entity_final_20230112_20230712_fixmerge.dta`. Both unscaled HHI and HHI times 10,000 were saved at single precision, so rounding the raw series again can change the last digits. Includes the final and earlier entity counts, plus active addresses from the daily transaction export. |
| `merge_hhi.csv` | Daily clean HHI, entity count and active addresses from `h1_placebo_modelready_20220615_20221215.csv`. The archived name predates the terminology used in the report. |
| `shanghai_hill.csv`, `merge_hill.csv` | Daily positive-entity count and Hill xi for each benchmark tail from the two `h2alpha_daily_entity_clean_*_v2.csv` exports. The reconstruction calculates k as the ceiling of the tail fraction times the positive-entity count and Pareto alpha as 1/xi. It rounds alpha to single precision before multiplying by 10,000. |
| `eth_ratios.csv` | Derived from the Bitfinex ETH/USD daily file `Bitfinex_ETHUSD_d.csv` attributed in its header to [CryptoDataDownload](https://www.cryptodatadownload.com/). Retains relative closes and high/low ratios for the two event windows only. |
| `usd_trading.csv` | Trading-date levels from the Price column of the two project exports named `US Dollar Index Historical Data*.csv`. Their headers do not establish the vendor. Each non-trading day inherits the preceding level. |
| `announcements.csv` | CPI, US nonfarm payroll and FOMC release flags from the two project macro calendars. Only announcement dates are stored. Any flagged release sets the daily macro indicator to one. |

The return conventions were inferred by reproducing all 366 daily observations
from the original prices. Shanghai uses first differences of log closes, with
single-precision logs expressed relative to the preceding January 11 close.
The Merge uses simple close-to-close returns, with levels divided by the
preceding June 14 close. Daily volatility in both windows is the Parkinson
range measure, `log(high / low) / sqrt(4 * log(2))`. Prices enter at single
precision. The Merge also saves volatility at single precision.

Event day counts as post. The Shanghai trend starts at one and its interaction
uses days since April 12, 2023. The Merge tail trend is relative to September 15,
2022. For Merge HHI, `h1_trend` starts at one and `h1_post_trend` uses that
same origin. Preserving these conventions matters for the reported Post term.

## Differences between the source populations

| Event | HHI count in report | Clean HHI count | Full population for benchmark Hill estimates | Full population for alternative tail shares and HHI |
| --- | ---: | ---: | ---: | ---: |
| Shanghai | 17,128,427,537 | 17,128,422,806 | 17,096,797,363 | 17,096,797,363 |
| Merge | 15,528,427,708 | 15,528,427,708 | 15,529,303,547 | 15,528,427,708 |

These totals count entity-days before selecting any tails. The reported Shanghai
HHI count matches the earlier `hhi_entity_20230112_20230712.csv` series. The
count accompanying the final HHI is lower by 4,731. The regression uses the
final HHI and one observation per day. Changing the count alone leaves all
coefficients unchanged. The Merge alternative-tail population differs from the
benchmark Hill population by 875,839 entity-days. The recovered [Merge HHI](sql/recovered/11_hhi_daily_20220615_20221215_entity_clean_final.sql)
removes protocol names and aggregates by entity ID. The [Hill distribution](sql/recovered/20_entity_daily_balance_clean_20220615_20221215_v2.sql)
uses ID, name and label without those exclusions. The missing address tables
prevent attributing the gap to particular addresses. Both populations are retained.

The supplementary cutoffs use approximate quantile thresholds and include
balances tied at those thresholds. They can differ from the benchmark
exact-rank counts even at the same nominal cutoff. The 20 export checks
verify dates, ranges, denominators and, where available, alpha times xi.
The archived HHI, xi, share and histogram inputs remain aggregates.

## Reproducing the data collection

The [collection guide](bigquery/README.md) gives dependencies, data definitions,
commands, historical evidence and limitations for each stage. The offline
runner tests the 28 numbered queries, 12 [diagnostic queries](sql/diagnostics/)
and 12 generated single-cutoff queries on synthetic inputs. It separately
compares nine complete daily CSVs and two K-grids with the archived results.
New cloud data can enter through the [two export queries](sql/exports/) and
[regression importer](bigquery/IMPORT.md).

The [label adapter](make_map.py) can retrieve the digest-verified research
snapshot. No labels, credentials or cloud project IDs are needed for the
offline run. Historical address balances are missing. The public tables change,
and rerunning the collection can consume substantial cloud resources.
