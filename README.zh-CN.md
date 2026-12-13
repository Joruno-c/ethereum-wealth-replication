# 论文复现指南

**研究与论文贡献者**　[@Joruno-c](https://github.com/Joruno-c) 和 [@Lycheenut24](https://github.com/Lycheenut24) 共同完成研究和论文撰写。

[英文说明与表图页码](README.md) · [论文正文及附录](reference/manuscript.pdf) · [摘要与表格核验指南](reference/README.md)

本项目以 2026 年 4 月报告的最终打印版为准。论文正文从摘要开始，保留参考文献和附录。声明、签名、学号等个人资料已移除。涉及历史数据源的授权范围，请在公开分享前另行核实。

## 下载和运行

1. 在 GitHub 的 **Code → Download ZIP** 下载并解压。进入含有 `reproduce.py` 的文件夹，打开终端。
2. 安装 Python 3.12 和 R 4.4，确保终端能找到 `Rscript`。如果 R 安装在自定义位置，可将环境变量 `RSCRIPT` 设为 Rscript 可执行文件的完整路径。
3. Windows 首次运行下方命令。程序会创建项目专用的 Python 环境，安装所需依赖并运行全部复现步骤。

~~~powershell
py -3.12 reproduce.py --setup
~~~

macOS 或 Linux 可使用 `python3.12 reproduce.py --setup`。首次安装缺少的依赖需要联网。本次实测环境为 Windows、Python 3.12.10、R 4.4.2、haven 2.5.4 和 sandwich 3.1-1。依赖装好后，Windows 使用 `py -3.12 reproduce.py` 即可离线重跑。无需 Stata、Office、云端账户或数据库密钥。

## 查看结果

先打开 **`outputs/REPORT.md`**。该文件在全部步骤成功后生成，列出核心系数、差异和软件版本。运行失败时请查看终端显示的出错步骤。重新运行会更新同名输出。只检查文件完整性可执行 `py -3.12 reproduce.py --verify-only`。

| 内容 | 位置 |
| --- | --- |
| 链上日度面板重建、43 个序列的核对 | `outputs/sources/` |
| 表 1–3、A3–A7、A10–A13 和完整回归系数 | `outputs/h12/` |
| 使用重建面板重新估计的结果 | `outputs/h12/rebuilt/` |
| 表 4–5、A8–A9、A14–A15、跨国面板和 PCA 权重 | `outputs/h3/` |
| 图 1–7、A1–A11 的 PDF、PNG 和数值核对 | `outputs/figures/` |
| 指标说明表 A1a、A1b、A2 及全部原文表格 | [reference](reference/) |

程序重算 18 张实证表并绘制 18 幅图。另 3 张定义与来源说明表直接保留原文。绘图代码采用跨平台字体和版式，原始排版可在论文 PDF 中核对。

## 逐项核验示例

- **表 2**　在 `outputs/h12/verification.csv` 和 `outputs/h12/rebuilt/verification.csv` 分别筛选 `table = 2`、`row = 3`、`column = hhi_market`。两条路径的上海升级斜率变化均为 0.9319，标准误为 0.0405。
- **表 5**　在 `outputs/h3/estimates.csv` 中筛选 `Baseline`、`(3) + Macro controls` 和 `ca_score`。该列使用 145 个国家的 673 条记录，系数为 0.00194。
- **图 A8**　将 `outputs/figures/h2_pre_event_ks_by_cutoff.csv` 按 `ks_stat` 升序排列。最小值约为 0.04757，对应 1% 的尾部阈值。

## 审查时需注意

两套 H1、H2 面板各自通过了 444 个非空结果单元格的比对。H3 的 114 项数值核对与原始 Stata 结果一致。论文中有两处显示值与重算结果不同，程序会在 `outputs/h3/report_differences.csv` 如实列出。

| 位置 | 论文 | 重算 |
| --- | ---: | ---: |
| 表 4 的滞后通胀率最大值 | 21922.760 | 21922.762 |
| 表 5 第一列的整体 R² | 0.995 | 0.9944762884，保留三位为 0.994 |

上海升级窗口的 HHI 构造计数采用早期导出值，比清理后多 4,731 个实体日，两者的回归样本均为 182 天。表 A6 的基准计数与替代阈值实际计数也有差异，程序同时保留两种口径。详见[上游数据说明](sources/README.md)和[回归设定](h12/README.md)。

**离线复现从归档的汇总数据和指标摘录开始。** 部分原始地址级中间表已经清理，缺少完整的历史标签快照和部分原始查询。现有资料足以重建分析面板、重新估计各模型和生成表图，无法严格从原始区块链逐地址重演当年的全部提取过程。仓库把历史 SQL 与重建示例分开保存。默认程序不会运行收费查询。跨国部分从已核对国家名称的排名和指标数据开始，详见[跨国面板说明](h3/README.md)。
