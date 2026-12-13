# The Nexus between Blockchain Institutions and Wealth Distribution

**Evidence from Ethereum and Cross-Country Panels** · Replication materials for the April 2026 final report

**Research and manuscript** · [@Joruno-c](https://github.com/Joruno-c) and [@Lycheenut24](https://github.com/Lycheenut24) jointly conducted the study and wrote the paper.

[Abstract](reference/README.md#abstract) · [Review manuscript](reference/manuscript.pdf) · [中文复现指南](README.zh-CN.md) · [BigQuery collection and SQL](sources/bigquery/) · [Daily data](sources/README.md) · [Ethereum models](h12/README.md) · [Country panel](h3/README.md) · [Figure guide](figures/README.md)

The package regenerates **18 empirical tables and 18 figures**. Three additional tables document the index inputs, processing rules and variable definitions. All 21 printed tables are available as [reference CSVs](reference/). The verification compares newly computed results with the printed tables and original estimation exports. The report below identifies two discrepancies.

## Run the study

1. Download **Code → Download ZIP** and extract it, or clone this repository. Work in the directory containing `reproduce.py`.
2. Install **Python 3.12** and **R 4.4** with `Rscript` on PATH. The tested environment used Python 3.12.10 and R 4.4.2 on Windows. On Windows the runner also searches the standard Program Files R installation. For a custom installation, set `RSCRIPT` to the executable path.
3. Run the following command in the extracted directory. It creates a project Python environment, installs Python dependencies, installs any missing R packages in a project library and runs every stage.

~~~powershell
py -3.12 reproduce.py --setup
~~~

For macOS or Linux, use `python3.12 reproduce.py --setup`. The first setup needs access to PyPI and CRAN for missing packages. The tested Python versions are in [requirements.txt](requirements.txt). The R packages used were haven 2.5.4 and sandwich 3.1-1. Setup reuses installed R packages and requests available CRAN releases for missing packages. The run records the R, haven, sandwich and zoo versions in `outputs/R-versions.txt` and the summary report. No Stata, Microsoft Office, wallet files, cloud credentials or paid API calls are required.

For subsequent runs, or an existing environment with the dependencies installed, run **`python reproduce.py`**. On Windows the equivalent is `py -3.12 reproduce.py`. This mode works offline. The analysis writes under `outputs/` and replaces prior generated results with the same filenames. Use `python reproduce.py --verify-only` for a dependency-free SHA-256 check of the supplied data, scripts and reference files.

**Start with `outputs/REPORT.md` after a successful run.** It summarizes the estimates, the two known differences, the software versions and the validation files. A missing input, unexpected numerical difference or incomplete figure set produces a nonzero exit status. Avoid editing files covered by [SHA256SUMS](SHA256SUMS) in the review copy. For extensions, use a separate copy and run the individual scripts.

## Locate an exhibit

Use the [reference guide](reference/README.md) to compare a printed result with its computed counterpart. For instance, the [Table 2 check](h12/README.md#how-to-check-the-report) traces the Shanghai HHI slope change through both panel builds.

Each calculated table has the name `table_<id>.csv`. A figure has both `Figure_<id>.pdf` and `Figure_<id>.png`. The PDF pages below refer to the review copy, counting the abstract as page 1.

| Exhibit | PDF pages | Content | Output or source |
| --- | ---: | --- | --- |
| Tables 1–3 | 19, 21, 24 | Shanghai descriptives and two interrupted time-series analyses | `outputs/h12/` |
| Tables 4–5 | 31 | Complete-case descriptives and two-way fixed effects | `outputs/h3/` |
| Tables A1a, A1b, A2 | 46–48 | Indicator sources, index rules and variable definitions | [A1a](reference/table_A1a.csv), [A1b](reference/table_A1b.csv), [A2](reference/table_A2.csv) |
| Tables A3–A7 | 49–51 | HAC lags, controls, pre-trends, alternative tails and placebos | `outputs/h12/` |
| Tables A8–A9 | 52 | Panel attrition and robustness tests | `outputs/h3/` |
| Tables A10–A13 | 53–54 | On-chain correlation matrices | `outputs/h12/` |
| Tables A14–A15 | 55 | Country correlations and variance inflation factors | `outputs/h3/` |
| Figures 1–7 | 19–30 | Timeline, daily series, weekly estimates, slope comparisons and index construction | `outputs/figures/` |
| Figures A1–A11 | 56–66 | Coefficient, tail-fit, stability and placebo diagnostics | `outputs/figures/` |

The manuscript is the academic body of the print version, with figures, references and appendices. The signed forms and personal front matter are omitted. The PDF bookmarks go to each exhibit. The CSVs preserve repeated labels from merged cells. The equation in the A2 adoption definition is transcribed in plain text. Earlier script filenames and figure numbers can differ from the print version.

## What the checks establish

| Stage | Rebuilt from | Verification |
| --- | --- | --- |
| [SQL logic](sources/bigquery/) | Synthetic addresses, labels, transfers and transactions | 28 numbered statements and 12 diagnostic queries plus 12 generated cutoff queries translated and run locally in DuckDB |
| [Historical query exports](sources/bigquery/HISTORY.md) | Nine saved daily CSVs and two K-grids | 11,222 checks covering 366 days. All 36 baseline coefficients and standard errors match to four decimals |
| [Daily inputs](sources/) | Daily HHI and Hill exports, price ratios and calendar inputs | 7,876 values across 43 series checked against three archived panels, plus 3,648 rows of diagnostic inputs |
| [H1 and H2](h12/) | Archived panels and, separately, reconstructed daily panels | Both fits match all 444 nonempty result cells in 12 tables. The two fits also agree on coefficients, standard errors and adjusted R² within tolerance |
| [H3](h3/) | Eight country-coded extracts, including adoption ranks, wealth, financial indicators and macro controls | Nine models, 114 checks against historical Stata results. The three baseline samples contain 762, 759 and 673 observations |
| [Figures](figures/) | Model output, cutoff grids, histograms and institutional definitions | 3,824 numerical entries checked against seven historical exports. The regenerated plots use a portable layout. The original graphics are in the manuscript |

Under market controls, the daily HHI slope changes by **+0.9319** around Shanghai and **+0.3712** around the Merge. In the fully controlled country panel, the adoption coefficient is **+0.00194**. The weekly pre-trend tests reject flat leads. These are event-time patterns and conditional associations. The H3 index calibration uses the full historical source grid, including years after some observations.

## Differences from the printed report

| Item | Printed | Recalculated |
| --- | ---: | ---: |
| Table 4, maximum lagged inflation | 21922.760 | 21922.762 |
| Table 5, model 1 overall R² | 0.995 | 0.9944762884, or 0.994 to three decimals |

The runner retains the independent estimates and writes both differences to `outputs/h3/report_differences.csv`. See [H3 verification](h3/README.md) for the underlying Stata checks. The main coefficient estimates agree at the reported precision. The original time origins, two-stage rounding in Table 1, and the distinction between regression observations and entity-day counts are documented in [the daily methods](h12/README.md). In particular, the Shanghai HHI construction count in the paper exceeds the cleaned count by 4,731 entity-days. Both use 182 daily regression observations. Table A6 uses benchmark counts. The alternative exports supply separate diagnostic counts.

## Scope of replication

The empirical replication begins with **archived research extracts**. To follow the upstream work, run `python sources/bigquery/pipeline.py` for the query order and `python sources/bigquery/pipeline.py --step 01` for the first query. The [collection guide](sources/bigquery/) traces the public Ethereum tables through entity construction, HHI, exact-rank Hill estimates and the two regression exports. It identifies 15 recovered research queries and separates the new exports from the historical workflow.

The public label snapshot matches the research digest. The original address balance snapshots and some intermediate tables are unavailable. Repeating the SQL against current public data can produce different aggregates and incur substantial charges. The main command runs local tests only. The [historical comparison](sources/bigquery/HISTORY.md) records CSV rounding differences separately from the two printed-table discrepancies.

The country data start with selected indicator series and the original country/rank harmonization. Optional extraction scripts document how the research files were reduced. Unused workbook content, complete vendor downloads, identity mappings, account credentials and personal records are excluded. This copy is intended for academic review. No additional redistribution rights to third-party data are granted by this repository.
