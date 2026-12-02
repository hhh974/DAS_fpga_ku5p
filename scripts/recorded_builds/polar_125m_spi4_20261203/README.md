# 125 MS/s 幅相 / SPI x4 实际构建快照

本目录保存 `_report/b5/` 中实际使用的构建、检查、打包脚本和输入记录；来源路径、字节数及 SHA-256 见 [provenance.json](provenance.json)。功能源码为 `523d4a55e02a121b204a8dfc6e5a4a32efb590f9`，基于 `f16161b` 修复 INIT/FIFO 复位 CDC。完整记录见 [构建验证](../../../verification/POLAR_125M_SPI4_BUILD_20261203.md)。

`prepare_build.py` 从修复暂存副本创建隔离工程，保留源码 ZIP/哈希，并复制同源 IP 输出。会话寄存器 IP 已在 b4 强制重建，b5 核对真实端口及 DCP 身份；`build_latest.tcl` 完成新的顶层综合和实现，旧 routed DCP 仅作物理参考。复制的中断顶层运行状态由 `reset_copied_run_state.ps1` 单独备份，未删除已完成的 IP 结果。`export_latest.tcl` 通过最终检查后从同一设计导出 BIT/LTX/BIN/DCP。

`verify_release.py --staged-source` 先检查时序、CDC/DRC、约束覆盖、SPI 属性、探针及负载身份；`promote_sources.py` 在基线哈希和 Git 状态守卫下备份并推广 11 个修复文件。功能提交后再次以活动源码验证，才由 `package_release.py` 核对回归、主机运行库及 ZIP，并由 `publish_release.py` 发布副本。脚本不会替代人工差异审阅或自行放宽物理检查。

本次新增复位单元测试与真实 FIFO 会话集成的入口为工程 `verification/run_session_checks.py`；`check_reset_cdc.tcl` 使用实际 FIFO IP 对比修复前后 CDC，明确检查无剩余黑盒。10 km 补充测试在 `_report/b4/check_10km.py` 中执行，此处保存其逐字节副本，发布包同时保留修改过的激励文件；对应数据通路未被本次复位修复改动。`package_host.py` 从此前通过测试的 Release 构建复制主机，核对 15 个对应源码与 DLL 依赖。原生风格门禁失败、缺少技能依赖和未渲染时序图单独记录。

## 原位置与前提

- Vivado：`E:/2026.1/Vivado`；隔离工程：`D:/vbuild/H7_20261203_cdc/project_1.xpr`。
- 原报告及脚本：`D:/vivado_project/H7_KU5P/_report/b5/`；功能源码和输出目录均写入脚本。
- 布线参考：`_report/bitstream_pcie_led_20261124/output/H7_DAS_pcie_led_20261124_spi4_routed.dcp`。
- 真实 FIFO 仿真网表来自 `D:/vbuild/H7_20261124_led/`，其有效 XCI 与当前工程逐字节一致。
- 主机 Release 源自 `_report/d4/stage/host/H7_CaptureControl/build-msvc64/release/`，另需本机 MSVC/Qt 运行库。

这些是实际运行快照，保留绝对路径与生成前提，不能直接从本目录执行，也不是从干净克隆开始的一键构建工具。校验器原本核对的是构建时活动源码；后续文档提交后直接重跑会因文档哈希变化而拒绝，需使用记录的源码提交/快照复现。完整日志、DCP、生成缓存、源码备份 ZIP 未纳入 Git。

本次对快照进行了逐字节哈希核对与 Python 语法检查；构建本身使用原报告目录中的脚本。没有下载 FPGA、编程 Flash 或执行上板测试。
