# Figures and diagnostic checks

Run `python figures/run.py` after `Rscript --vanilla h12/run.R`. Each figure is written as PDF and PNG to `outputs/figures/`. Figure numbers follow the [print manuscript](../reference/manuscript.pdf). The drawings have been re-typeset in Matplotlib. Font metrics, layouts and histogram bin edges can vary from the Word figures.

**Check Figure A8.** Open `outputs/figures/h2_pre_event_ks_by_cutoff.csv` and sort by `ks_stat`. The smallest value is 0.04757 at the 1% cutoff. The `ks_stat` row in `outputs/figures/verification.csv` compares all 12 plotted points against the [archived series](../reference/diagnostics/h2_pre_event_ks_by_cutoff.csv).

| Figure | Data and calculation |
| --- | --- |
| 1 | Date ranges of the two panels and the institutional event dates |
| 2, 4 | Daily unadjusted HHI and Pareto α multiplied by 10,000, with separate least-squares lines before and from the event date. The Merge tail series uses the historical decimal CSV |
| 3, 5 | `weekly_for_plot.csv` from the daily models, full controls and a linear trend, weeks −12 through 12. The omitted week is −1. Vertical bars show Newey–West lag 7 intervals using residual t critical values |
| 6 | Market-controlled Post × Trend coefficients and standard errors. As in the original comparison, four-decimal estimates are plotted with ±1.96 times the four-decimal standard errors |
| 7 | Financial index construction diagram adapted from the original Python source. See [H3](../h3/README.md) for the indicator-specific rules and the PCA calculation |
| A1, A2 | Centered event-time coefficients, with and without the full control set. These differ by design from the market-control comparison in Figure 6 |
| A3–A6 | The two `h2_kgrid_3dates*` exports give 150 cutoffs for each of three days per event. The script checks the reciprocal relationship between α and ξ and plots three ranges |
| A7 | Shanghai pre-event means across the daily cutoff exports, with pointwise intervals of ±1.96 sample standard errors |
| A8 | The Shanghai pooled pre-event histogram determines the cutoff bin. The entire boundary bin is included. The Pareto fit starts at its lower edge. KS is the largest absolute gap between the cumulative bin frequencies and fitted CDF at the midpoints |
| A9 | Seven-day pooled balance histograms by event and period. The script reconstructs reverse cumulative counts and retains bins with 0 < CCDF ≤ 0.15. Both axes use natural logarithms |
| A10 | Two 500-draw placebo distributions using a common sampled sequence of break dates. The vertical line marks the actual event coefficient under full controls |
| A11 | Shanghai slope shifts from all 12 diagnostic cutoffs, with full controls and lag 7 intervals |

The [original R scripts](original/) retain earlier working labels such as “Staking” for the Merge, and earlier figure numbers. Their output paths require the historical file layout. The reviewer entry point uses [run.py](run.py), [index_diagram.py](index_diagram.py) and the current [analysis](../h12/README.md).

**Independent check.** The seven CSVs under [reference/diagnostics](../reference/diagnostics/) are author exports from the original plotting workflow. After rebuilding the numerical series, the program checks 3,824 numeric entries and the accompanying labels for A1, A2 and A7–A11. Numeric tolerances are 1e-9 absolute and 1e-8 relative. The detailed comparison appears in `outputs/figures/verification.csv`. The remaining plots use checked daily inputs, regression outputs or institutional descriptions. Verification does not compare image pixels.
