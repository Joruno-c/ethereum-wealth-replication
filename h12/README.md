# H1 and H2 · Daily Ethereum analysis

Run these commands from the repository root. They need R, `haven` and `sandwich`.
The development run used R 4.4.2, haven 2.5.4 and sandwich 3.1-1.

```sh
Rscript --vanilla h12/run.R
Rscript --vanilla sources/run.R
Rscript --vanilla h12/run.R --rebuilt
```

The first command fits the archived Stata panels and writes `outputs/h12/`.
The next two rebuild daily series from the supplied aggregates and fit those
series in a separate directory, `outputs/h12/rebuilt/`. Both runs use the
archived threshold exports for alternative tail indicators and cutoff grids.
The earlier decimal CSV export is retained for the plots specified below.
For the scope of the upstream reconstruction, see [sources](../sources/README.md).

## How to check the report

Open the corresponding `table_*.csv` beside `verification.csv`. The script
computes the results before reading the [reference tables](../reference/).
It compares 444 nonempty result cells across 12 tables, including significance
stars, parenthesized standard errors, counts, control flags and test decisions.
It checks the empty upper triangles of the correlation matrices separately
from this count. It ignores capitalization, grouping commas and whitespace.
It checks by table, row and column position, skipping descriptive labels.
Any disagreement stops the run with a nonzero exit code.

**Check Table 2.** In `outputs/h12/verification.csv`, select `table = 2`,
`row = 3` and `column = hhi_market`. The Shanghai slope change with market
controls is 0.9319 (HAC standard error 0.0405). Repeat the same filter in
`outputs/h12/rebuilt/verification.csv` to check the independent panel build.

| Final report | Calculation | Additional files in the output directory |
| --- | --- | --- |
| 1 | Shanghai means, sample SDs and R type 7 quantiles | `descriptive_statistics.csv` |
| 2 and 3 | Three interrupted time-series models per event, each with and without market controls | `coefficients.csv` |
| A3 and A4 | HAC lags 7, 14, 30 and three control sets | `coefficients.csv` |
| A5 | Joint Wald F tests of weeks -12 through -2 | `pretrend_tests.csv`, `weekly.csv` |
| A6 | Top shares and within-tail HHI under full controls | `alternative_coefficients.csv` |
| A7 | Two-sided Shanghai placebo tests | `placebo_dates.csv`, `placebo_statistics.csv` |
| A10 to A13 | Pearson correlations and two-sided t tests | Lower triangles in the individual tables |
| Figures 2 to 6 | Daily values, weekly estimates and market-controlled slopes | `shanghai.csv`, `merge_h1.csv`, `merge_h2.csv`, `weekly_for_plot.csv`, `coefficients.csv` |
| Figures A1 and A2 | Event-centered level and slope shifts | `h1_core_coefficients_for_plot.csv`, `h2_core_coefficients_for_plot.csv` |
| Figures A7, A10 and A11 | Cutoff stability, placebo draws and regression sensitivity | `h2_pre_event_stability_by_cutoff.csv`, `h2_placebo_posttrend_distribution.csv`, `h2_sensitivity_posttrend_by_cutoff.csv` |

## Input provenance

All files below are in [data](data/). These are daily aggregates. The analysis
does not need individual wallet records, account credentials or a database login.

| File or group | Source and role |
| --- | --- |
| `panel_H1_H2alpha_20230112_20230712_v2.dta` | Shanghai research panel, 182 dates from 12 January through 12 July 2023 |
| `h1_placebo_modelready_20220615_20221215_v6.dta` | Merge HHI panel, 184 dates from 15 June through 15 December 2022. The historical file name refers to the secondary event |
| `panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta` | Merge alpha panel, same 184 dates |
| `panel_H1_H2alpha_20220615_20221215_v2_merged_ok.csv` | The decimal export used for Merge alpha in Figures 5 and A2. Small differences from the binary panel are visible at full precision |
| `alt_tail_*pct.csv` | Eight daily BigQuery exports for 0.1%, 0.5%, 1% and 5% thresholds in both windows. The word `staking` identifies the Merge window |
| `h2_daily_cutoff_*pct.csv` | Twelve Shanghai daily BigQuery exports for 1% through 10%, 12% and 15%. These use approximate quantiles. The corresponding benchmark regressions in Tables 2 and 3 use the main panel's tail series |

## Original scripts for audit

The [original](original/) folder contains the main archived analysis scripts
with local paths redirected into this repository. The scripts preserve the
historical numbering, spreadsheet exports and package dependencies. They are
included for inspection. Use `Rscript --vanilla h12/run.R` for the verified run.

| Archived script | Corresponding work in this package |
| --- | --- |
| `make_h1_h2_manuscript_tables.R` | `run.R` and `tables.R` reproduce Table 1, the market-control models, A4 and the placebo summary. `diagnostics.R` now generates the underlying placebo coefficients |
| `make_table2_with_no_controls.R` and `make_table3_with_no_controls.R` | `run.R` and `tables.R` reproduce the paired uncontrolled and controlled columns of the final Tables 2 and 3 |
| `make_appendix_reg_tables.R` | The earlier A1, A2 and A3 correspond to final A5, A3 and A6 respectively. `diagnostics.R` and `tables.R` provide the final order and diagnostics |

## Specification details that affect interpretation

The regressions use one observation per date. The event dates are 12 April 2023
and 15 September 2022. The dependent variables are entity HHI and Pareto alpha
for the top 5% and 10%, each scaled by 10,000. Table A3 also reports unscaled HHI.
All specifications include an intercept, trend, post indicator and slope shift.
Market controls are ETH return, realized volatility, USD index and weekend.
Full controls add active addresses and a US macro announcement indicator.
The ETH series uses log returns for Shanghai and simple returns for the Merge.

**Time origin.** The stored variables use three codings. Let `i` be the
one-based row index, `d` the signed number of days from the event, and
`post = 1[d >= 0]`.

| Panel | Trend | Post × Trend |
| --- | --- | --- |
| Shanghai H1 and H2 | i | post × d |
| Merge H1 | i | post × i |
| Merge H2 | d | post × d |

For Merge H1, the event date is row 93. The fitted jump at that date equals
the Post coefficient plus 93 times the slope-shift coefficient. Figures A1 and
A2 center time at the event and compare no controls with full controls.
Changing the time origin leaves the slope shift unchanged. For Table A6 both
windows use the H2 time convention for their respective events.

**Inference.** Newey–West standard errors use the Bartlett kernel,
`prewhite = FALSE`, `adjust = TRUE` and lag 7 unless stated otherwise.
Regression tests and exported confidence bounds use residual t degrees of
freedom. Stars indicate two-sided p-values below 0.10, 0.05 and 0.01.
Weekly fits assign `floor(d / 7)` to bins -12 through 12 and omit week -1.
They include a linear trend and full controls. Each fit uses 175 days.
Table A5 displays zeros because subtracting the F CDF from one loses precision.
`pretrend_tests.csv` computes the small positive upper-tail probabilities directly.

**Placebos.** Both tails use the same 500 dates drawn with replacement from
days 31 through 152, inclusive, with R seed 20260418 and rejection sampling.
Each break uses an event-centered trend and full controls. Repeated dates
reuse the same fitted slope. The p-value is
`(1 + count(abs(fake) >= abs(observed))) / 501`. The exceedance counts are
262 for the top 5% and 230 for the top 10%.

**Construction counts.** The printed counts sum daily entity or tail counts.
They do not determine regression degrees of freedom. Shanghai HHI retains
17,128,427,537 entity-days from the archived panel. The cleaned HHI export
has 17,128,422,806, a difference of 4,731. In Table A6 the report uses the
corresponding main-panel tail counts. The alternative thresholds select
slightly different numbers of entities. `alternative_coefficients.csv`
provides both `count_n` (reported) and `threshold_count` (actual diagnostic export).

**Display precision.** Table 1 follows the intermediate precision of the v12
manuscript and the three-decimal formatting applied in v13. For example, the
USD index mean 102.9034612 and first quartile 102.0624981 first appeared as
102.9035 and 102.0625. The final report displays 102.904 and 102.063.
The full-precision statistics are exported separately. The regressions always
use the daily values.
