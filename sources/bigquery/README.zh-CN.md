# 从 BigQuery 数据收集到表 2、表 3

[英文步骤及 SQL 直达链接](README.md) · [原始汇总导出](historical/) · [导出校验方法](HISTORY.md) · [新数据导入接口](IMPORT.md)

## 审稿人可直接运行的核验

在项目根目录执行 `py -3.12 reproduce.py --setup`。该命令完成依赖安装后，依次检验 SQL 计算逻辑、历史导出和论文模型。默认不读取 Google Cloud 凭据，不运行线上查询。依赖已经装好时，可在 Windows 单独执行以下步骤。

~~~powershell
.\.venv\Scripts\python.exe sources/bigquery/pipeline.py
.\.venv\Scripts\python.exe sources/bigquery/test_sql.py
.\.venv\Scripts\python.exe sources/bigquery/check_exports.py
Rscript --vanilla sources/bigquery/import_panels.R --historical
~~~

| 能验证什么 | 验证依据 | 查看位置 |
| --- | --- | --- |
| SQL 能否把输入转成预期结果 | 用 SQLGlot 将 40 份研究流程 SQL 和 12 条单阈值查询转换到 DuckDB。在内存中用合成交易、余额和标签运行，并用单独编写的公式核对 | [测试样本与预期值](test_sql.py) |
| 研究当时导出了什么 | 保留的 9 份完整日表和 2 份三日阈值表，覆盖 366 天、1,830 组日度尾部和 900 个阈值点 | `outputs/bigquery/historical/export_checks.csv` |
| 用当时的 CSV 重估是否一致 | 从 6 份原始汇总 CSV 构造两份日表，保留市场控制变量，重估 12 个模型，并核对 36 个系数、标准误和显著性 | `outputs/bigquery/historical/comparison/coefficient_comparison.csv` |

筛选 `event = shanghai`、`outcome = hhi`、`spec = market`、`term = post_trend`，可以核对表 2 的 **0.9319**。`imported_estimate` 来自保留的汇总 CSV，`archived_estimate` 来自归档回归面板，`delta_estimate` 是两者之差。上海 25、26 的早期计数逐日匹配论文面板，合计比最终口径多 4,731 个实体日。回归仍用 05 的最终 HHI。上海 HHI 的原始 CSV 只保存九位小数，重新缩放后有 92 天与 Stata 存储值存在微小差异。36 个系数及标准误均一致到小数点后四位。

## 数据如何构造

编号对应 [01–07、25–28 归档语句](../sql/archive/)、[08–22 找回的研究 SQL](../sql/recovered/) 和 [23–24 新增的导出语句](../sql/exports/)。01–06 来自查询历史，07 来自保存的区间构造代码。25–28 来自查询历史，用于核查早期 HHI 计数及补充控制变量。08–22 来自 2026 年 4 月研究记录，有表名、行数及导出文件佐证，但缺少独立的已完成作业日志，无法证明每句与提交给云端的版本逐字相同。旧的 [演示 SQL](../sql/reconstruction/) 仅供对照。

| 步骤 | 上海升级窗口 | Merge 窗口 |
| --- | --- | --- |
| 窗口内逐地址的每日 ETH 净变化 | 01 | 10 |
| 窗口结束后净变化和期末余额 | 02 → 03 | 08 → 09 |
| 每日活跃地址 | 04 | 12 |
| 实体集中度 HHI | 05 | 11 |
| 正余额样本和精确排名的 Hill 指数 | 06 → 16 → 17 | 20 → 21 |
| 三个日期的阈值稳定性检验 | 16 → 18 → 19 | 20 → 22 |
| 每日回归变量导出 | 23 | 24 |

1. **取链上记录。** 从 `bigquery-public-data.crypto_ethereum` 读取 `traces`、`blocks`、`balances` 和 `transactions`。按 UTC 日期、区块高度匹配，地址转小写，转入值减转出值，wei 除以 10¹⁸ 得到 ETH。窗口内使用正值 trace，未筛选执行是否成功。窗口结束后仅保留成功的普通 call。每日活跃地址只统计成功交易的收发双方并去重。
2. **倒推每日余额。** 用提取时的余额减去窗口结束后的净流入，得到窗口末余额。日期 t 的收盘余额等于窗口末余额减去 t 之后的累计净流入。不同阶段的过滤规则有差异，这个余额是研究采用的估计值。
3. **合并地址。** 用步骤 00 的公开标签按地址关联。优先采用标准化的名称，其次采用首个非空标签。没有匹配的地址单独计入。共享标签可能合并不相关的持有人。
4. **计算 HHI。** 上海 05 从正余额锚点回推总量与平方和，计数只纳入正余额实体，回推的负余额仍可能影响总量和平方和。Merge 11 先按名称排除部分协议合约，再按实体 ID 聚合，对正余额份额求平方和。
5. **计算尾部。** 上海 06、16 将正余额区间展开。Merge 20 先逐地址展开 184 天，再按实体 ID、名称和首个标签分组，没有套用 11 的合约排除规则。21 选取正余额。因此要保留 Merge 的两种样本口径，历史计数相差 875,839 个实体日。余额降序排列后，取 `k = ceil(n × p)`，第 k 个余额为 `xmin`，前 k 个余额的 `log(x / xmin)` 均值为 Hill ξ，Pareto α 为其倒数。
6. **构造补充检验。** Merge 的 07 依赖 09、10，供替代尾部和直方图使用。13–15 保留交易数和质押净流量等辅助变量。[诊断查询](../sql/diagnostics/) 使用近似分位数时包含阈值处的并列值，其人数可能不同于精确排名。[阈值代码](cutoffs.py) 可以逐个生成历史 CSV 对应的 SQL。

## 可选的云端重跑

先查看 [历史表规模](table_inventory.csv)。步骤 20 的历史表约 783 亿行、9.4 TB。请先评估查询和存储费用。以下命令只打印 SQL 或下载已校验的公开标签，不执行 BigQuery 查询。

~~~powershell
py -3.12 sources/bigquery/pipeline.py --step 01
py -3.12 sources/bigquery/pipeline.py --step 17
py -3.12 sources/bigquery/pipeline.py --step h2_daily_cutoff_5pct
py -3.12 sources/make_map.py --download outputs/private/map.csv
~~~

[公开标签固定版本](https://github.com/brianleect/etherscan-labels/blob/923aba72c7e2d0682f7ae6194b6140bd90668dc9/data/etherscan/combined/combinedAllLabels.json) 的 SHA-256 与历史快照完全相同，生成的 29,772 行映射所需四列已逐行核对。按[英文指南中的建库和导入命令](README.md#00--build-and-load-the-label-map)，在自有云项目的全新 US 数据集中导入一次。3,263 个名称为空，导入时需保留空值处理约定，历史导入设置未独立保存。不要提交标签文件或登录凭据。

程序按单条查询操作。先指定 `--project`、`--dataset`、`--step` 与 `--dry-run` 预检，确认依赖表存在。只有显式加入 `--execute --max-bytes 正整数` 才会提交实际查询，单条扫描上限不包含存储费。按 [执行示例](README.md#inspect-then-submit-a-single-step) 依次完成以下两条路径。

- 上海升级为 01 → 02 → 03 → 04 → 05 → 06 → 16 → 17 → 23。
- Merge 为 08 → 09 → 10 → 11 → 12 → 20 → 21 → 24。

23 和 24 写出 `outputs/bigquery/exports/shanghai.csv` 与 `merge.csv`。运行 `Rscript --vanilla sources/bigquery/import_panels.R outputs/bigquery/exports` 即可对照新数据和历史结果。新数据的比较文件位于 `outputs/bigquery/`，与历史核验分开。

**严格复现的边界。** 上海和 Merge 的余额回推分别记录于 2026 年 3 月 11 日、4 月 9 日。原始余额快照和部分中间表已经清理。仅固定查询中的截止日期，再配合今天的余额表，会混用不同时点的数据。仓库能重现从已存汇总到回归结果的过程，并演示从地址到汇总的计算，但无法保证重新查询当前公链得到逐地址相同的历史余额。行情及宏观变量见[日度数据来源](../README.md)，跨国研究另见[国家面板构造](../../h3/README.md)。
