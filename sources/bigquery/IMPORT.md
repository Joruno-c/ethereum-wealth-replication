# Compare fresh Ethereum daily exports with the study

Run the importer from the repository root after exporting both event windows
to a separate directory. It runs offline with R, `haven` and `sandwich` and
does not need cloud credentials. Use the same dependencies as the main
replication. For example, if the raw CSVs are in `outputs/bigquery/exports/`, run

```sh
Rscript --vanilla sources/bigquery/import_panels.R outputs/bigquery/exports
```

The command validates both exports, rebuilds the daily on-chain variables and
refits the 12 regressions in Tables 2 and 3. It holds the original market
controls fixed. The resulting comparison is separate from the archived
replication. Differences are recorded as **imported minus archived**. The
script never replaces a differing observation with its archived value.

## CSV contract

Use one UTF-8 CSV per event, with a header and one row per calendar day.
The importer sorts the rows by date. Use decimal points and no thousands
separators. Each required column must appear once. Extra columns are ignored.

| File | Inclusive range | Event day | Rows |
| --- | --- | --- | ---: |
| `shanghai.csv` | 2023-01-12 to 2023-07-12 | 2023-04-12 | 182 |
| `merge.csv` | 2022-06-15 to 2022-12-15 | 2022-09-15 | 184 |

```csv
date,hhi_entity,n_entities,active_addr_cnt,n_entities_positive,hill_xi_top5pct,hill_xi_top10pct
```

| Column | Meaning |
| --- | --- |
| `date` | UTC date in YYYY-MM-DD format |
| `hhi_entity` | Entity HHI on its original scale, greater than zero and at most one |
| `n_entities` | Number of entities in the HHI calculation |
| `active_addr_cnt` | Daily active-address count |
| `n_entities_positive` | Positive-balance population for the Hill estimates |
| `hill_xi_top5pct`, `hill_xi_top10pct` | Positive Hill xi estimates. The importer computes Pareto alpha as the reciprocal |

Missing or duplicate dates, unexpected dates, missing values, non-finite
numbers, invalid ranges and fractional counts stop the import. Counts must be
positive integers. HHI and tail populations can legitimately differ. Both files
must pass validation and estimation before the script starts writing results.
On a validation failure any older results remain in place.

## Reading the results

A successful import replaces the following five generated files under
`outputs/bigquery/`. Keep the raw input directory separate from that path.

| File | What to inspect |
| --- | --- |
| `shanghai.csv`, `merge.csv` | Newly assembled regression panels. The columns `hhi_input` and `hill_xi_*` retain the incoming series |
| `comparison_summary.csv` | A row per event and variable with number of differing days, largest and mean absolute changes, and sum of signed changes |
| `daily_comparison.csv` | Imported and archived values plus their difference for each date and variable |
| `coefficient_comparison.csv` | Both estimates, HAC standard errors, p-values and adjusted R², with signed differences for each of 36 reported terms |

For the six preferred slope shifts, filter `coefficient_comparison.csv` to
`spec = market` and `term = post_trend`. The `none` rows give the unadjusted
specifications. Each uses a constant, linear trend, event indicator and
post-event slope term. The market specification adds ETH return, realized
volatility, USD index and weekend. The standard errors use Newey–West lag 7,
no prewhitening and the finite-sample adjustment. The p-values use residual
t degrees of freedom. Changes to active addresses or counts alone cannot
change these regressions, since neither enters the baseline equations.

### Which inputs change

The two exports supply all daily HHI, count and Hill inputs. Tail sizes are
the ceilings of 5% and 10% of the positive population. Alpha is rounded to
single precision before scaling by 10,000. Shanghai HHI and scaled HHI are
rounded independently to single precision. Merge HHI is first rounded and
then multiplied by 10,000. The script reconstructs event variables from the
dates. The Merge HHI fit uses `h1_trend` and `h1_post_trend`. The tail fits
use the event-centered Merge trend. See the [time conventions](../../h12/README.md).

The archived panels in [h12/data](../../h12/data/) supply the comparison
regressions and fixed market and calendar controls for the new panels.
The comparison uses the archived [daily aggregates](../data/) for the original
unscaled HHI input, cleaned count and Hill xi. The archived `n_entities`
column records the count used in the paper and `n_clean` records the final
HHI count. Both columns in the imported panel use the new HHI count.
The importer does not regenerate alternative thresholds, histograms, weekly
event studies or the country-year analysis.

## Historical exports

To compare the saved full-length [query exports](HISTORY.md), run

```sh
python sources/bigquery/check_exports.py
Rscript --vanilla sources/bigquery/import_panels.R --historical
```

Historical mode reads the assembled CSVs from `outputs/bigquery/historical/`
and writes its five files to the `comparison/` subdirectory. It verifies
the 36 reported terms against the archived regressions at four decimals,
including standard errors, adjusted R² and significance stars. This additional
check applies only to the historical inputs. Supplying a fresh export directory
keeps the comparison descriptive and writes directly to `outputs/bigquery/`.

## Offline example

To test the comparison without querying BigQuery, run

```sh
Rscript --vanilla sources/bigquery/import_panels.R --example
```

This reads the existing HHI and Hill aggregate files as a stand-in for the
two exports and writes only to `outputs/bigquery/example/`. It deliberately
uses the final HHI counts and the unscaled HHI series. Two Shanghai differences
illustrate why the comparison retains both sides.

* The final HHI count is 4,731 entity-days below the earlier count reported in
  the paper. See [source populations](../README.md).
* The archived Shanghai HHI input is already single precision. Multiplying that
  saved number by 10,000 and rounding again differs from the independently
  saved scaled HHI on 39 dates. The maximum difference is about 0.00001526.
  The largest absolute change among the 36 reported coefficient estimates in
  this example is below 0.000001.

These checks compare archived aggregates. A new extraction can produce larger
changes because the underlying balances, labels and population filters may
differ. A successful import confirms that the files can be analyzed. It does
not establish that a fresh query reproduces the original chain snapshot.
