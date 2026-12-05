# 构建与验证脚本

## 当前验证入口

- [双偏振完整构建](build_polarization_bitstream.tcl)：支持 `all/synth/impl/export`，执行完整综合、布局布线、时序/CDC/DRC 检查及配套 BIT/LTX 导出；本轮实际结果见[整片构建记录](../verification/POLARIZATION_XY_FULL_BUILD_20261205.md)。
- [双偏振产物独立回读](../verification/verify_polarization_build.py)：核对原始实现报告、冻结源码清单、BIT 器件头与载荷、LTX UUID/探针及 SPIx4 配置。
- [双偏振工程接口刷新](prepare_polarization_xy.tcl)：升级两项自定义 IP、校验 BD、生成 FIFO 计数和调试探针。
- [双偏振工程展开检查](check_polarization_synthesis.tcl)：FIFO 综合网表和顶层 RTL 展开，不生成 bitstream。
- [双偏振模块综合检查](check_polarization_modules.tcl)：最小依赖的独立内存工程，避免套用板级引脚约束。
- [双偏振 xsim 回归](../verification/run_polarization_checks.py)：先生成匹配本分支配置的 FIFO 综合网表；结果见[验证记录](../verification/POLARIZATION_XY_VALIDATION.md)。
- [独立配置/IP/BD 静态检查](../verification/verify_axi_lite_reg.py)
- [窗口及 DDR 几何数学模型](../verification/window_capture_model.py)
- [Vivado/xsim 窗口及历史回归](../verification/run_window_checks.py)：先准备匹配的真实 FIFO 网表。
- [已有 BIT 转 SPI x1 BIN](../verification/export_mt25qu256_spi1_bin.tcl)：用于匹配的历史 SPI x1 镜像，不能将其用于最新 SPI x4 镜像的位宽转换。

命令和前提见 [根目录 README](../README.md)。保留原脚本位置，避免改变其基于 `__file__` 的路径计算。

## 已使用的构建流程快照

[125 MS/s / 会话接口 2 / SPI x4 快照](recorded_builds/polar_125m_spi4_20261203/README.md)保存本次复位 CDC 修复后的隔离构建、检查和发布脚本。包含源文件备份/推广守卫、真实 FIFO CDC 对比、最终物理检查及镜像一致性校验。实际验证见 [构建记录](../verification/POLAR_125M_SPI4_BUILD_20261203.md)。

[PCIe LED / raw CHA / SPI x4 构建快照](recorded_builds/pcie_led_spi4_20261124/README.md)保存 2026-11-24 启动、2026-11-25 完成的实际脚本及配套输入。2026-11-26 整理时逐字节复制并核对 SHA-256，纳入 Git；原件继续保留在 `_report`。

这些历史快照保留日期、绝对路径、输出覆盖行为和已有 IP checkpoint 前提，用于追溯与恢复，**不能直接从新目录执行**。当前双偏振构建入口 `build_polarization_bitstream.tcl` 按自身路径定位工程；本轮在独立工作树实际构建，但没有额外进行干净克隆重建验证。


## 会话管理回归

[run_session_checks.py](../verification/run_session_checks.py) 需要 --fifo-netlist 与短路径 --output，验证复位边界、会话CDC及真实FIFO集成链。当前协议与初始化行为见 [会话协议](../docs/SESSION_PROTOCOL_20261202.md)，本轮结果见 [验证记录](../verification/DAS_SESSION_VALIDATION_20261202.md)。
