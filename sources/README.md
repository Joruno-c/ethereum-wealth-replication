# How the daily Ethereum panels were assembled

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
benchmark Hill population by 875,839 entity-days. The exports do not establish
the exact reason for that gap. Neither population should be silently substituted
for the other.

The supplementary cutoffs use approximate quantile thresholds and include
balances tied at those thresholds. They can differ from the benchmark
exact-rank counts even at the same nominal cutoff. The 20 export checks
verify dates, ranges, denominators and, where available, alpha times xi.
The archived HHI, xi, share and histogram inputs remain aggregates.

## Optional BigQuery audit

These SQL files document the upstream workflow. **They were not run in the
reviewer test.** Execution can process billions of rows and incur substantial
charges. Review the queries and estimated costs first. The archive uses a new
empty dataset named `eth_work` in the executing project, in the same location
as the public Ethereum tables. Project identifiers and job metadata were
removed. Table creation statements fail if a destination exists.

1. [sql/archive](sql/archive) holds the latest available Shanghai statements
   from the project query history (01–06) and the saved Merge interval query
   (07). Queries 01–03 use `bigquery-public-data.crypto_ethereum` traces, blocks
   and balances to reconstruct the event-window anchor and daily changes.
   Query 04 counts distinct senders and recipients of successful transactions.
   The trace filters used within and after the window differ. The post-window
   query uses the current UTC date and the balance table can change over time.
2. Queries 05–07 need `eth_work.entity_map_from_combinedalllabels_prelim`.
   The optional Python 3 command
   `python sources/make_map.py combinedAllLabels.json /private/path/map.csv`
   accepts a separately obtained label snapshot. Import its CSV as four STRING
   columns with a header. The script lowercases addresses, keeps the first
   record for each normalized address, and uses the lowercased name or the
   first label as the entity key. All 29,772 rows matched the four relevant
   columns of the archived map in a local check. The script records the input
   SHA-256. No identity map or cloud login is distributed. A label shared by
   many addresses can pool unrelated holders.
3. Query 05 reconstructs the Shanghai HHI using changes in balances and
   squared balances. Its change terms do not explicitly truncate reconstructed
   negative balances. Query 06 constructs positive-balance intervals under a
   separate filter. Query 07 requires the 2022 anchor and daily changes.
4. [sql/diagnostics](sql/diagnostics) holds the original alternate-share,
   tail-HHI, histogram and cutoff-grid queries. The archived diagnostic CSVs
   preserve the original runs of approximate quantiles.
5. [sql/reconstruction](sql/reconstruction) contains illustrative replacements
   for missing queries. Files 01–04 adapt the Shanghai extraction to the Merge.
   `merge_hhi.sql` shows the HHI formula on positive intervals.
   `exact_tail.sql` illustrates exact ranks for a chosen input population.
   The final benchmark v2 extraction queries and original address-level
   intermediate tables were unavailable. These examples do not guarantee
   identical raw-chain results.
