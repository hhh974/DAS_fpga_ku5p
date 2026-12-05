# 双偏振 RAW / 会话接口 3 / SPI x4

目标器件 `xcku5p-ffvb676-2-i`，Vivado 2026.1。X 接 CHA、Y 接 CHB；
`DATA_MODE=2` 保存两路各 500 MS/s、14 位符号扩展为 16 位的交织原始样点。
复位默认仍为模式 0。默认每路 N=5000，一帧 20,000 字节、625 个 DDR 拍。

完整综合、实现和已约束路径时序通过：WNS `+0.208 ns`，
WHS `+0.010 ns`，WPWS `+0.000 ns`；
setup/hold/pulse width 违例端点均为 0，内部未约束端点为 0。严重 CDC/DRC 为 0。
普通告警及逐项复核证据见完整构建说明和报告包。
BIT 与 LTX 从同一次已布线设计导出并核对；实际生成时间以 BIT 头和 `build_info.json` 为准。

本次 Vivado 在报告 Bitgen 成功后没有返回，保留现场后结束了该进程。独立 Vivado
`write_cfgmem` 读取验证正常退出，12,436,520 字节配置负载与 BIT 去头内容逐字节一致。
[恢复验证记录](board_files/ARTIFACT_RECOVERY.json) 明确保留导出进程异常退出状态；
没有生成表示原导出命令正常返回的 `BUILD_COMPLETE.ok`。

## 配套文件

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| [H7_DAS_RAW_XY_20261205.bit](board_files/H7_DAS_RAW_XY_20261205.bit) | 12,436,735 | `1a1c75d78156afb97b8dff36dd299ea7005b4cdf840a072adc96619cfe9eb41c` |
| [H7_DAS_RAW_XY_20261205.ltx](board_files/H7_DAS_RAW_XY_20261205.ltx) | 115,052 | `7b9dda988a1ffa2be80122334da7b1e564a38e51f14c938fda27ab86bc600bf0` |

同时提供 [校验表](board_files/SHA256SUMS.txt)、[构建指标](board_files/build_info.json)、
[硬件源码清单](source_manifest.json) 和 [原始验证报告 ZIP](verification_reports.zip)。
完整日志索引、校验值和修复记录见[构建证据](../../verification/POLARIZATION_XY_FULL_BUILD_EVIDENCE.json)
及[构建说明](../../verification/POLARIZATION_XY_FULL_BUILD_20261205.md)。本目录对应提交中的源码
是本版交付源码；源码清单记录的父提交是修复前的版本，逐文件哈希包含本轮 CDC 修复。

## 使用范围

使用本目录中的 BIT/LTX 配对文件。V3 客户端须按[工程接口](../../docs/POLARIZATION_XY_ENGINEERING.md)
执行 STOP、快照/INIT、配置和 START，再等待 J8 触发。历史 Qt V2 客户端不能直接控制此版本，
本包不含新版 Qt 可执行程序。

本次没有下载硬件或写入 Flash。SYSREF、ADC SYNC 等板外时序仍待实测；当前约束保持明确的
外部时序预算和既有例外，不能据此宣称所有板外接口已完成时序验收。FIFO 仍为 512 拍，
持续吞吐、短窗帧率、PCIe 争用、高水位以及 X/Y 相位/时延校准仍需板测。
原生严格风格门禁未全部通过，规格 SVG 未渲染；独立仿真和实现结果不能替代这些项目。
