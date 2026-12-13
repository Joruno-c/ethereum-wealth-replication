# From historical query exports to Tables 2 and 3

Run from the repository root. The first step uses only the Python standard
library. The second uses the same R packages as the main replication.

```sh
python sources/bigquery/check_exports.py
Rscript --vanilla sources/bigquery/import_panels.R --historical
```

The [nine complete CSVs](historical/) contain daily aggregates. The two
[cutoff grids](../../figures/data/) are reused directly. The retained records
span 182 Shanghai days and 184 Merge days. Short 100-row previews and duplicate
copies were excluded. No addresses, labels or cloud credentials are needed.

| Query | Historical records |
| --- | --- |
| [04 and 05](../sql/archive/) | Shanghai active addresses and final entity HHI |
| [11 and 15](../sql/recovered/) | Merge final HHI and joined daily controls. The 184 dates, counts, balances and HHI values agree between the two exports. Active addresses come from the joined output of query 15, which retains the controls from queries 12–14 |
| [17 and 21](../sql/recovered/) | Full v2 daily tail series at 0.1%, 0.5%, 1%, 5% and 10% |
| [25 and 26](../sql/archive/) | Early Shanghai entity HHI. The archived panel retains the preliminary count on all 182 days and the final HHI from step 05 |
| [27 and 28](../sql/archive/) | Shanghai transaction counts and staking flows, checked separately from the model variables |
| [19 and 22](../sql/recovered/) | 150 cutoffs per date for the day before the event, the event day and the end of each window |

The Python script joins the six main historical exports by date, matching the fields in
[23](../sql/exports/23_shanghai.sql) and [24](../sql/exports/24_merge.sql).
It writes `shanghai.csv`, `merge.csv` and `export_checks.csv` under
`outputs/bigquery/historical/`. The normalized [source series](../data/)
are used only for cross-checks. Each audit row reports the comparison count,
number of nonzero differences, maximum absolute difference and tolerance.
The script fails if a date, cutoff or comparison falls outside the checks.

The 11,222 numerical checks cover the daily inputs, 1,830 date–tail pairs
and 900 grid points. The estimated tail size must equal the ceiling of the
population times the tail fraction. Alpha times Hill xi must be within
`1e-12` of one. Across the 30 overlapping date–cutoff pairs, population,
tail size and both balance limits match exactly. The largest alpha or xi
difference is below `2.66e-12`, within the `1e-11` comparison tolerance.

## Reading the historical comparison

The [R importer](IMPORT.md) writes `coefficient_comparison.csv` and the other
four files to `outputs/bigquery/historical/comparison/`. This keeps historical
checks separate from fresh imports. Historical mode fails if a coefficient,
standard error, adjusted R² or significance flag changes at report precision.
In the historical run, all 36 coefficients and standard errors match the
archived regressions at four decimals and all significance stars agree. The
largest absolute coefficient difference is below `6e-7`.

The final Shanghai count is 4,731 entity-days below the earlier panel count.
The full Shanghai CSV stores raw HHI to nine decimal places. Its raw and
scaled fields differ from the single-precision Stata values by less than
`1e-9` and `8e-6`, respectively. Recomputing scaled HHI from this CSV's raw
field changes 92 dates at stored precision. The optional `--example` command
instead starts with the Stata-derived series and changes 39 dates.

This chain verifies the saved aggregates and their regression consequences.
It does not replay the SQL against a live blockchain snapshot.
