# 工程目录整理记录

日期：2026-11-26。活动工程：`D:/vivado_project/H7_KU5P/project_1.xpr`。整理前 HEAD：`4d0f54d`，分支：`feature/raw-adc-upload`。

## 改动范围

- 新增根目录 README、目录说明、脚本入口、发布索引和归档索引。
- 将 7 个已使用构建/校验脚本及 4 个配套输入逐字节复制到 `scripts/recorded_builds/pcie_led_spi4_20261124/`，保存来源路径及 SHA-256，原件保持原位。`.gitattributes` 对此快照关闭文本换行转换，并将原有 CRLF 识别为合法换行，保留其他空白检查，以保证重新检出后来源哈希仍成立。
- 在 `releases/pcie_led_spi4_20261124/` 保存最新上板包副本和受 Git 管理的发布清单；大文件仍由 `.gitignore` 排除。原 BIT/LTX/BIN/PRM/DCP 和报告未移动或覆盖。
- 将 29 项历史资料及根目录日志移入 `archive/local/20261126/`，共 8,149 个文件、约 245.17 MiB，逐文件记录原位置、目标位置、长度和 SHA-256。没有删除文件。
- 更新采集 README 的阶段性构建状态，并为历史 Flash SPI x1 文档增加最新 SPI x4 发布入口。
- 未改动 RTL、测试程序、XPR、XDC、BD、XCI 或活动 IP。`ddr4_test`、共享 RTL、构建缓存和 `_report` 原始证据保持原位。

## 备份与原有改动

整理前对 170 个 Git 跟踪文件保存了逐字节 ZIP 备份和哈希清单：

- `_report/organization_20261126/prechange_tracked.zip`
- `_report/organization_20261126/baseline_tracked.json`
- `_report/organization_20261126/baseline_status.txt`
- `_report/organization_20261126/baseline_xpr.diff`

原有 `project_1.xpr` 未提交差异是文件排列和报告文件名变化；本轮保持其字节及差异，不纳入此次提交。

## 本轮执行的检查

| 检查 | 方法与结果 |
| --- | --- |
| 归档完整性 | 比较完整路径集合、文件数、字节数和全部 8,149 个文件的 SHA-256；移动后通过，原位置已腾空 |
| 活动文件保留 | 与整理前哈希逐一比较；仅 `.gitattributes`、`.gitignore`、采集 README 和历史 Flash 文档发生预期变化，其他 166 个原有跟踪文件保持；最新构建身份清单中的 78 个源文件哈希也全部匹配 |
| 构建快照 | 11 个文件与原件逐字节/哈希一致；2 个 Python 脚本使用 `ast.parse` 检查语法，不执行脚本 |
| 发布完整性 | 校验清单中的 6 项文件长度与 SHA-256；上板 ZIP 的 20 个成员 CRC、包内 `DOWNLOAD_SHA256SUMS.txt` 列出的 19 个成员哈希通过 |
| 工程引用 | 解析 XPR，40 个直接文件引用均存在；检查 BD 的 7 个 XCI 引用和两个自定义 IP 清单中的文件存在性 |
| 配置与接口静态检查 | `python -X utf8 verification/verify_axi_lite_reg.py`：退出码 0，START/STOP/raw 模式、IP-XACT、BD、PCIe/MIG、XPR/约束检查通过 |
| 独立数学模型 | `python -X utf8 verification/window_capture_model.py`：退出码 0，几何、DDR 边界、采样数和延迟检查通过 |
| 文档与 Git | 31 个本地 Markdown 链接存在，11 个快照文件使用保留字节的 Git 属性；JSON 清单、忽略规则及暂存范围检查通过，`git diff --check` / `git diff --cached --check` 通过 |

哈希检查的详细本机记录在 `_report/organization_20261126/`。本记录中的“通过”只指上列本轮检查；历史构建时序仍以原构建记录为准。

## 未执行及保留边界

没有重新运行 xsim、Vivado 综合、实现、bitstream 导出或硬件测试。没有修改构建脚本逻辑，未直接执行快照中的 Tcl/Python 脚本。

没有运行 RTL 原生技能的 `compile`、`ast`、`readability`、`comment`、`naming`、`profile`、`testbench`、`toolchain` 八项门禁；本次没有修改 RTL。Python 的 `ast.parse` 是脚本语法检查，不是 RTL 的 `ast` 门禁。

回归脚本默认真实 FIFO 网表当前缺失，已在入口说明其前提；本轮没有自动生成或替换网表。没有将缓存可再生性写成已验证，也没有删除缓存。发布包副本用于集中查找，归档用于恢复原路径，均不是异盘备份。
