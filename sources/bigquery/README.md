# From Ethereum traces to the daily research data

[中文数据收集指南](README.zh-CN.md) · [Historical CSV checks](HISTORY.md) · [New data and regressions](IMPORT.md) · [All SQL](../sql/)

**Review without a cloud account.** The [main command](../../README.md#run-the-study) runs two independent checks. First, [test_sql.py](test_sql.py) translates the 40 workflow SQL files in the study workflow and 12 generated cutoff queries to DuckDB. It executes them on synthetic data, with external database access disabled. Independent calculations check the two event windows, including failed calls, address grouping, negative balances, protocol exclusions and ties. Approximate-quantile results are checked conditional on each returned threshold.

Second, [check_exports.py](check_exports.py) reads nine historical exports and two K-grids. It checks 11,222 values and builds 366 rows in the same format as the two review queries. [import_panels.R](import_panels.R) refits the 12 main regressions with fixed market controls. See [the results and tolerances](HISTORY.md). **Neither check contacts BigQuery.** Only an independent cloud run could test current schemas, permissions, capacity and execution costs. Even a successful run on current data would use a different balance snapshot.

## Read the queries in order

Run these commands from the repository root. They only print the plan and individual queries.

~~~sh
python sources/bigquery/pipeline.py
python sources/bigquery/pipeline.py --step 01
python sources/bigquery/pipeline.py --step 20
python sources/bigquery/pipeline.py --step h2_daily_cutoff_5pct
~~~

| Output | Shanghai, 12 Jan–12 Jul 2023 | Merge, 15 Jun–15 Dec 2022 |
| --- | --- | --- |
| Address-level daily net changes | [01](../sql/archive/01_delta_daily_20230112_20230712.sql) | [10](../sql/recovered/10_delta_daily_20220615_20221215.sql) |
| Window-end anchor | [02](../sql/archive/02_delta_post_20230712_total.sql) → [03](../sql/archive/03_base_balance_asof_20230712_v2.sql) | [08](../sql/recovered/08_delta_post_20221215_total.sql) → [09](../sql/recovered/09_base_balance_asof_20221215_v2.sql) |
| Successful transactions, distinct active addresses | [04](../sql/archive/04_ctrl_active_addr_std_20230112_20230712.sql) | [12](../sql/recovered/12_ctrl_active_addr_std_20220615_20221215.sql) |
| Entity HHI | [05](../sql/archive/05_hhi_daily_20230112_20230712_entity_clean_final.sql) | [11](../sql/recovered/11_hhi_daily_20220615_20221215_entity_clean_final.sql) |
| Daily distribution and benchmark tails | [06](../sql/archive/06_entity_balance_intervals_clean_20230112_20230712.sql) → [16](../sql/recovered/16_entity_daily_balance_clean_20230112_20230712_v2.sql) → [17](../sql/recovered/17_h2alpha_daily_entity_clean_20230112_20230712_v2.sql) | [20](../sql/recovered/20_entity_daily_balance_clean_20220615_20221215_v2.sql) → [21](../sql/recovered/21_h2alpha_daily_entity_clean_20220615_20221215_v2.sql) |
| Export to the regression importer | [23](../sql/exports/23_shanghai.sql) | [24](../sql/exports/24_merge.sql) |
| Three-date K-grid, 150 cutoffs per date | 16 → [18](../sql/recovered/18_entity_daily_balance_h2_3dates_v1.sql) → [19](../sql/recovered/19_h2_kgrid_3dates_v1.sql) | 20 → [22](../sql/recovered/22_h2_kgrid_3dates_20220615_20221215_v1.sql) |
| Histograms and alternative tails | 06 → [diagnostics](../sql/diagnostics/) | 09 and 10 → [07](../sql/archive/07_entity_balance_intervals_20220615_20221215_addv1.sql) → [staking diagnostics](../sql/diagnostics/) |

**Shanghai count audit.** Steps [25](../sql/archive/25_hhi_daily_20230112_20230712_entity_prelim.sql) and [26](../sql/archive/26_hhi_entity_20230112_20230712_export.sql) rebuild the preliminary count using steps 00, 01 and 03. They do not apply the final protocol exclusions. The preliminary count matches the daily panel count for all 182 dates. It exceeds the cleaned count by 4,731 entity-days. Use 05 for the regression HHI. Steps 27 and 28 reconstruct optional Shanghai transaction counts and staking flows.

**Evidence.** Steps 01–06 come from saved Shanghai query history and 07 from the saved Merge interval workflow. Steps 08–22 were recovered from SQL recorded in the project's April 2026 research notes. The retained exports and [table inventory](table_inventory.csv) help identify the versions. Completed-job records are missing for these 15 statements, so exact correspondence to the submitted text cannot be certified. Project IDs were removed and queries create new tables without overwriting existing ones. Steps 23–24 are new review exports. Steps 25–28 preserve four additional statements from the Shanghai query history. The [earlier illustrative SQL](../sql/reconstruction/) is excluded from the plan. Blank inventory cells indicate missing metadata. Rows and bytes describe stored results before cleanup, not estimated query costs.

## How the variables were constructed

1. **Flow and anchor.** Steps 01 and 10 join `crypto_ethereum.traces` to `blocks` on block number, convert wei to ETH, and sum receipts minus sends per lowercase address and UTC day. The window includes positive-value traces without a success filter. Steps 02 and 08 count only successful positive-value ordinary calls after the window through the current UTC date. Steps 03 and 09 subtract the post-window net flow from `crypto_ethereum.balances` using a full join. The reconstructed close on day `t` equals the anchor minus changes strictly after `t`. These filters do not capture every possible balance change. Treat the result as the study's balance proxy.
2. **Timing.** The Shanghai post-window and anchor records date to 11 March 2026 UTC and the Merge records to 9 April 2026 UTC. The public balances and trace histories used then are no longer frozen in this package. Changing `CURRENT_DATE` alone while using a later balances table would mix vintages. For a new run, record the job IDs, timestamps, source versions and map digest. Retain consistent snapshots if available.
3. **Concentration.** HHI is the sum of squared balance shares. Shanghai 05 starts with positive address anchors and reverses changes to totals and squared totals. It counts positive entities but may include negative reconstructed balances in the moments. Its exclusion rules include the deposit contract address. Merge 11 removes matching protocol names, aggregates by entity ID and uses positive entity intervals. Both use step 00 below.
4. **Upper tails.** Shanghai 06 and 16 expand cleaned positive intervals. Merge 20 expands all addresses over 184 days in floating point, then groups by entity ID, name and primary label without the HHI name exclusions. Step 21 retains positive balances. The Merge Hill population exceeds the HHI count by 875,839 entity-days. Different definitions are visible in the SQL. The saved aggregates cannot allocate that gap address by address.
5. **Estimation.** For each date, rank positive balances descending with entity ID as the secondary key. For tail fraction `p`, retain `k = ceil(n × p)`. With the kth balance as `xmin`, `xi = sum(log(x / xmin)) / k` over the selected balances and `alpha = 1 / xi`. Steps 17 and 21 cover 0.1%, 0.5%, 1%, 5% and 10%. The benchmarks use 5% and 10%. The separate approximate quantile queries include ties. The [original cutoff generator](cutoffs.py) reproduces the combined query text and the twelve single-cutoff variants used for individual files. Approximate thresholds can vary between runs.
6. **Controls.** Steps 04 and 12 count distinct senders and recipients from `transactions` with `receipt_status = 1`. Optional 13–15 include transaction counts, deposits to the Beacon contract and withdrawals from `goog_blockchain_ethereum_mainnet_us.blocks`, with the Merge HHI join. The main regressions use the [market and calendar controls](../README.md#daily-data-and-transformations). The [country-year inputs](../../h3/README.md#inputs-and-construction) come from separate sources.

## Optional BigQuery run

**Check cost and storage before proceeding.** The historical Merge distribution in step 20 alone had 78,316,674,584 rows and roughly 9.4 TB of stored logical data. These steps can be expensive. Use an isolated project dataset, allow for table storage and set an expiration appropriate to the run. The default replication and the commands above never execute cloud queries.

### 00 · Build and load the label map

The [pinned upstream file](https://github.com/brianleect/etherscan-labels/blob/923aba72c7e2d0682f7ae6194b6140bd90668dc9/data/etherscan/combined/combinedAllLabels.json) matches the original file's SHA-256. The following command downloads it to memory and writes a new CSV under ignored local outputs. A local copy can replace `--download` with its file path.

~~~sh
python sources/make_map.py --download outputs/private/map.csv
~~~

The [adapter](../make_map.py) lowercases addresses, keeps the first occurrence, trims names, and chooses the first nonempty label. The entity key uses the normalized name, then label, then address. The four fields matched all 29,772 original records. The old inventory reflects additional unused fields. Generic names can pool unrelated addresses. No personal label file is committed.

For the following optional commands, install the [BigQuery CLI](https://docs.cloud.google.com/bigquery/docs/reference/bq-cli-reference), authenticate locally, and replace `your-project-id`. Create a **fresh US dataset** in your own project once. Set a default expiration, here seven days. Load the map only once into an empty destination. Repeating a load can append duplicate rows.

~~~sh
bq --project_id=your-project-id --location=US mk --dataset --default_table_expiration=604800 your-project-id:eth_review
bq --project_id=your-project-id --location=US load --source_format=CSV --skip_leading_rows=1 your-project-id:eth_review.entity_map_from_combinedalllabels_prelim outputs/private/map.csv address:STRING,name:STRING,primary_label:STRING,entity_id_prelim:STRING
~~~

Use the default empty CSV null marker. There are 3,263 blank names. This convention matters to the address fallback in 20. Historical CSV load settings were not independently archived. Confirm 29,772 rows after loading.

### Inspect, then submit a single step

First [dry-run](https://docs.cloud.google.com/bigquery/docs/running-queries#dry-run) each selected step. A dry run does not create missing prerequisites. After checking the estimate, submit that one step only if the cost is acceptable. The example execution cap is 100,000,000 bytes and may block even the first step. Choose the limit deliberately. [Maximum bytes billed](https://docs.cloud.google.com/bigquery/docs/best-practices-costs) applies per query and does not cap storage costs.

~~~sh
python sources/bigquery/pipeline.py --project your-project-id --dataset eth_review --step 01 --dry-run
python sources/bigquery/pipeline.py --project your-project-id --dataset eth_review --step 01 --execute --max-bytes 100000000
~~~

Use the same project and dataset for subsequent steps. The main panels require **01 → 02 → 03 → 04 → 05 → 06 → 16 → 17 → 23** and **08 → 09 → 10 → 11 → 12 → 20 → 21 → 24**. Execute 07 only after 09 and 10. Additional queries use their exact plan key. The wrapper reads SQL from the checked-in scripts, submits one statement via standard input, and writes only small SELECT outputs under `outputs/bigquery/exports/`. Move old exports before a new run.

After 23 and 24 have produced `shanghai.csv` and `merge.csv`, run the importer below. Compare the new series and model estimates in `outputs/bigquery/` using the [column guide](IMPORT.md). Historical verification stays under `outputs/bigquery/historical/`. New exports never replace the original study inputs.

~~~sh
Rscript --vanilla sources/bigquery/import_panels.R outputs/bigquery/exports
~~~
