# Manuscript and verification benchmarks

Open the [review manuscript](manuscript.pdf) and use the PDF bookmarks to locate an exhibit. The abstract is page 1 in this copy. The [project guide](../README.md) lists page ranges and run commands.

| Reference material | Where to compare after running the study |
| --- | --- |
| Tables 1–3, A3–A7 and A10–A13 | `outputs/h12/verification.csv` lists each printed and computed result side by side |
| Tables 4–5, A8–A9 and A14–A15 | `outputs/h3/report_differences.csv` identifies the two [documented differences](../h3/README.md) |
| [A1a](table_A1a.csv), [A1b](table_A1b.csv) and [A2](table_A2.csv) | These describe sources, index construction and variables. Inspect the index weights in `outputs/h3/pca_weights.csv` |
| [Seven diagnostic exports](diagnostics/) | `outputs/figures/verification.csv` reports numerical differences for Figures A1, A2 and A7–A11 |

The 21 table CSVs follow the printed layout. Merged headings repeat across columns. A coefficient and its standard error can span two lines within one CSV cell. Use a CSV reader that respects quotation marks to preserve those rows.

## Abstract

[@Joruno-c](https://github.com/Joruno-c) and [@Lycheenut24](https://github.com/Lycheenut24) jointly conducted the research and wrote the paper. The following text is reproduced from [page 1](manuscript.pdf#page=1).

> This paper examines whether protocol-level institutional changes in Ethereum coincide with changes in wealth distribution. It also tests whether cryptocurrency adoption is associated with wealth inequality in a country-year panel. The on-chain analysis focuses on the Shanghai Upgrade. The Merge provides secondary event evidence. The study measures whole-distribution concentration with an entity-level Herfindahl-Hirschman index. It measures upper-tail structure with Hill-based Pareto parameters for the top 5% and top 10% of the entity balance distribution. The main on-chain result is a structural break in the pace of deconcentration. Concentration fell before both protocol events, but this decline became materially weaker after each event. The upper-tail estimates also shift around the events. Yet the diagnostic evidence supports a cautious interpretation. The tail results indicate restructuring within the upper tail. The country-year panel shows a positive association between cryptocurrency adoption and wealth inequality across two-way fixed-effects specifications. The estimate remains positive after financial-development and macroeconomic controls are added, but statistical precision weakens in the fullest model. The panel design therefore supports a conditional-association interpretation. Overall, the evidence shows that major Ethereum protocol changes coincide with structural changes in on-chain wealth distribution. It also shows that higher cryptocurrency adoption is associated with higher wealth inequality across countries. The paper interprets these findings as event-time evidence and stable conditional association.
