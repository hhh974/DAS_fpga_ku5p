# 历史资料归档

2026-11-26 将不属于活动工程直接输入的旧分析资料、演示材料、备份和根目录日志移动到 `archive/local/20261126/`。没有删除文件；各项保留原名字和内部目录结构。

- [catalog.json](catalog.json)：受 Git 管理的移动汇总、文件数、字节数和完整清单哈希。
- `local/20261126/MANIFEST.json`：本机逐文件清单，记录原位置、归档位置和 SHA-256；不纳入 Git。
- 本次整理前的受 Git 管理文件备份在 `_report/organization_20261126/prechange_tracked.zip`。

归档包括 `_adc_spectrum_analysis`、`_ppt`、`working files`、2026-11-11 工程备份、早期工具报告、验收文档、soak/timeline 文件、ILA 采集记录，以及根目录原有 `.log`、`.jou`、`.pb` 文件。

## 如何恢复

1. 在 `catalog.json` 查找条目的 `source` 和 `destination`，两者均相对工程根目录。
2. 按完整清单核对归档文件哈希，确认原位置没有新文件或同名目录。
3. 关闭使用相关文件的工具，将整个条目从 `destination` 移回 `source`；不要合并覆盖已有目录。
4. 核对恢复后文件数和哈希。

历史 Python 虚拟环境、脚本中的绝对路径和演示编辑会话引用保持原样。归档不是路径迁移改造；需要重跑旧工具时，先恢复原位置或在新环境中单独适配。旧脚本可能修改当时的工程，不能因为被归档就直接执行。

`ddr4_test/` 及 `ddr4_test.gen/` 保留原位，原因是其共享 RTL 和旧 IP 输出依赖尚未拆分。`_report/` 和活动 Vivado 缓存也未迁移或清空。

`archive/local/` 是本机资料，不在 Git 中；需随工程另行备份。
