# H3 · Cryptocurrency adoption and wealth inequality

Run `python h3/run.py` from the repository root after installing the project dependencies. The calculation uses NumPy and SciPy only. It was tested with Python 3.12, NumPy 2.1.3 and SciPy 1.17.1. The eight input files in [data](data/) are sufficient for an offline run. All outputs go to `outputs/h3/`. The run regenerates the estimates before reading the reference tables and Stata checks.

The [original Table 5](original/H3.do) and [Table A9](original/H3_robustness_analysis.do) Stata specifications are provided for inspection. Both files are inert comment blocks. They omit machine-specific setup and persistent file writes and show the equivalent relative panel path. The Python run requires no Stata installation.

## Results and verification

**Check Table 5, column 3.** In `outputs/h3/estimates.csv`, filter to `Baseline`, `(3) + Macro controls` and `ca_score`. The 673 observations cover 145 countries. The estimate rounds to 0.00194 with a clustered standard error of 0.001005. Use the same filters in `check_stata.csv` to compare all six fields with the [original results](checks/).

| Report item | Generated CSV | Calculation |
| --- | --- | --- |
| Tables A1a–A1b, Figure 7 inputs | `winsorization`, `pca_weights`, `FI`, `FM` | Component transformations and index construction |
| Table 4 | `table_4` | Descriptives on the 673 observations in Model 3 |
| Table 5 | `table_5`, `estimates` | Three specifications with 762, 759 and 673 observations |
| Main-text magnitude | `magnitude` | Model 3 slope times the adoption interquartile range, about 0.093 Gini percentage points |
| Table A8 | `table_A8` | Coverage and missing counts, with overlapping exclusions counted for each affected variable |
| Table A9 | `table_A9` | Three common-sample models and three models with lagged adoption |
| Tables A14 and A15 | `table_A14`, `table_A15` | A14 uses Pearson correlations in the complete-case sample. A15 computes VIFs after removing country and year effects from each regressor. |

The [Stata exports](checks/) contain 13 baseline slope rows and six robustness rows. `check_stata.csv` compares the coefficient, clustered standard error, p-value, observation count, cluster count and overall R² for every row. All 114 comparisons must meet relative tolerance 1e-6 and absolute tolerance 1e-11 using NumPy's `isclose` rule. The separate report check compares the calculated displays to the printed tables in [reference](../reference/), ignoring whitespace and excluding the explanatory prose from A8. It records differences in `report_differences.csv` and stops on unexpected changes. Two discrepancies are preserved.

| Printed item | Recalculation | Printed value | Evidence |
| --- | ---: | ---: | --- |
| Table 4, maximum lagged inflation | 21922.762 | 21922.760 | Stata's descriptive CSV reports 21922.762 after single-precision import. |
| Table 5, Model 1 R² | 0.994 | 0.995 | The archived Stata result is 0.9944762884237371, which rounds directly to 0.994 at three decimals. |

## Inputs and construction

The CSVs are country-coded extracts of the research files. Blank values represent missing observations. The optional [extract.py](extract.py) records how the source columns were selected, joined and converted. The source workbooks and the providers' live databases are outside this package. The starting point for adoption is the project's country-name reconciliation and rank transcription. The analysis independently recomputes the score, indices, panel and all estimates.

| Extract | Source file names and coverage |
| --- | --- |
| `ranks.csv` | Country, ISO3, year and overall rank text from `crypto_adoption_index_2020_2025_main.csv`, derived from annual Chainalysis rankings. The extract uses 2020–2024 only. |
| `wealth.csv` | World Inequality Database `WGINI.xlsx`, Data sheet, 2020–2024. Wealth Gini, ghweal999j, p0p100, downloaded 14 April 2026. The four PPP/MER regional Russia and Central Asia aggregates are excluded. |
| `macro.csv` | Project country-year control sheets `GDP.xls`, `Inflation.xls`, `Trade.xls`, `unemployment.xls`, `urbanization.xls`, `Education.xls`, 2019–2023. The analysis takes the natural logarithm of GDP per capita. |
| `FIA.csv` | IMF Financial Access Survey, `Bank.csv` and `ATM.csv`, per 100,000 adults. |
| `FID.csv` | WDI `Bank credit to private.xlsx` and IMF `Pension.csv`. Annual pension fund assets as a percentage of GDP take priority over Q4. |
| `FIE.csv` | IMF Financial Soundness Indicators, `nim.xlsx` sheets im and ata, `spread.xlsx`, `roa.xlsx`, `roe.xlsx`. Matched interest margin divided by average total assets times 100 gives NIM. |
| `FMD.csv` | WDI `mc.xls` and `Stocks traded to GDP.xlsx`, both as a percentage of GDP. |
| `FME.csv` | WDI `str.xls`, turnover ratio. |

For complete source labels, units and processing rules see [A1a](../reference/table_A1a.csv), [A1b](../reference/table_A1b.csv) and [A2](../reference/table_A2.csv). Provider terms continue to apply to the underlying data.

1. `prepare.py` uses all ranked countries each year before merging with the wealth sample. It assigns the average remaining rank to the 2020 “Among lowest” group and computes `1 - (rank - 1) / (N - 1)`. The score retains nine decimals as in the archived CSV. See `adoption.csv`.
2. Index calibration preserves the original 2017–2025 source grid, including WDI aggregate codes, even though the regressions use only lagged values for 2019–2023. This uses later observations to calibrate the indices and supports retrospective analysis only. The original panel distinguished COD and COG after its duplicate audit. Each series is forward-filled within code. FIA and FID assign zero to missing raw values before pooling and winsorizing at the 5th and 95th percentiles. The other blocks assign zero to missing scores after winsorization and min–max normalization. NIM and the spread are reversed.
3. Each multivariate block uses normalized squared first principal-component loadings from standardized data as weights. Final weights are fitted on complete sub-index rows, then applied after replacing absent sub-index scores with zero. Aggregates are rescaled to [0, 1]. The market blocks preserve the project's intermediate CSV precision of nine decimals, or three significant digits below 0.0001.
4. The panel in `h3_lagged.csv` joins Gini and adoption in the same year and takes controls from the previous calendar year. The 762 unique observations cover 171 countries. Lagged adoption is formed on this matched panel and requires the immediately preceding year.
5. `run.py` estimates OLS with explicit country and year indicators, omitting the first country alphabetically and the earliest year within each sample. It uses country-clustered standard errors with correction `G/(G-1) × (N-1)/(N-K)` and t inference with G−1 degrees of freedom. K includes all estimated fixed effects. Generated log GDP and lagged adoption use Stata's default single precision. Descriptives reproduce the original single-precision CSV import. The estimates describe conditional associations.

## Optional rebuild of the input extracts

To audit the initial conversion with the original workbooks, place the named files in one flat directory and run `python h3/extract.py SOURCE_FOLDER NEW_DIRECTORY`. This optional step was tested with pandas 2.3.1, country_converter 1.3.2, openpyxl 3.1.5 and xlrd 2.0.2. The source snapshot matters because revisions and country-name mappings may change. Compare the resulting CSVs with the packaged input files before substituting a different vintage.

