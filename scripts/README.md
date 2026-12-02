# 构建与验证脚本

## 当前验证入口

- [独立配置/IP/BD 静态检查](../verification/verify_axi_lite_reg.py)
- [窗口及 DDR 几何数学模型](../verification/window_capture_model.py)
- [Vivado/xsim 窗口及历史回归](../verification/run_window_checks.py)：先准备匹配的真实 FIFO 网表。
- [已有 BIT 转 SPI x1 BIN](../verification/export_mt25qu256_spi1_bin.tcl)：用于匹配的历史 SPI x1 镜像，不能将其用于最新 SPI x4 镜像的位宽转换。

命令和前提见 [根目录 README](../README.md)。保留原脚本位置，避免改变其基于 `__file__` 的路径计算。

## 已使用的构建流程快照

[PCIe LED / raw CHA / SPI x4 构建快照](recorded_builds/pcie_led_spi4_20261124/README.md)保存 2026-11-24 启动、2026-11-25 完成的实际脚本及配套输入。2026-11-26 整理时逐字节复制并核对 SHA-256，纳入 Git；原件继续保留在 `_report`。

这些脚本保留日期、绝对路径、输出覆盖行为和已有 IP checkpoint 前提。快照用于追溯与恢复，**不能直接从新目录执行**。本工程当前没有经过验证的、从干净克隆开始的一键构建入口；本轮不将历史脚本包装成已经验证的可移植构建工具。


## 会话管理回归

[run_session_checks.py](../verification/run_session_checks.py) 需要 --fifo-netlist 与短路径 --output，验证会话CDC及真实FIFO集成链。当前协议与初始化行为见 [会话协议](../docs/SESSION_PROTOCOL_20261202.md)，本轮结果见 [验证记录](../verification/DAS_SESSION_VALIDATION_20261202.md)。
