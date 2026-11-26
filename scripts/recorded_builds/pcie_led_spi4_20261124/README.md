# PCIe LED / SPI x4 构建流程原样快照

来源：`_report/bitstream_pcie_led_20261124/`。源码提交：`3b3f295103dc2ea1babd7a6f06182456eb1cc01d`。每个快照文件的原路径、长度和 SHA-256 见 [provenance.json](provenance.json)。

| 文件 | 职责 |
| --- | --- |
| `build_latest.tcl` | 打开隔离工程，检查/刷新 IP，执行顶层综合和实现，设置审计/导出 hook |
| `post_synth_audit.tcl` | 检查频率计 CDC 寄存器、同步属性和 DCI 等结构 |
| `impl_limits.tcl` | 设置实现并发参数 |
| `audit_linked_io.tcl` | 检查已链接设计的 SPI 时钟和约束 |
| `export_latest.tcl` | 检查最终报告，导出同一次实现的 DCP、BIT、LTX、SPI x4 BIN |
| `verify_release.py` | 检查报告、隔离源码、BIT/BIN、LTX UUID，写入发布清单 |
| `package_release.py` | 打包经过校验的上板文件并写构建记录 |
| `FLASH_SPIX4.xdc` | 该次构建的 SPI x4 配置属性 |
| `source_commit.txt`、`source_identity.json` | 源码提交和输入文件身份 |
| `BOARD_TEST_README.txt` | 该次构建配套的原始上板说明 |

## 运行位置与依赖

- Tcl hook 通过 `[info script]` 决定报告目录；Python 校验器也以脚本所在目录定位部分输入。
- 构建工程为 `D:/vbuild/H7_20261124_led/project_1.xpr`，需要先准备隔离副本及已更新的寄存器 IP checkpoint。
- 原报告目录为 `D:/vivado_project/H7_KU5P/_report/bitstream_pcie_led_20261124/`。
- 增量布线参考仍指向 `_report/cdc_dci_20261123/output/H7_DAS_window_cdc_dci_20261123_routed.dcp`。
- 发布校验器还读取隔离构建日志、原始 XPR 快照、实现报告和调试核清单；仅本目录这 11 个输入文件不足以独立重现整次构建。

需要恢复原脚本时，依据 `provenance.json` 复制到记录的原位置；目标已有文件时先核对哈希，不覆盖不同内容。恢复文件不等于授权执行综合、覆盖发布输出或下载硬件。本轮没有执行这些历史脚本。

## 本次校验边界

只验证快照与原件逐字节一致，并检查 Python 语法；没有更改脚本逻辑，也没有重新运行 Vivado。原始构建结果见 [构建记录](../../../verification/PCIE_LED_SPI4_BUILD_20261124.txt)。
