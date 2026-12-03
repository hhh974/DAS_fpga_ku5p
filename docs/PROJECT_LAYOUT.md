# 工程目录与维护边界

整理日期：2026-11-26。活动工程路径保持 `D:/vivado_project/H7_KU5P/project_1.xpr`。

## 源码与配置

| 路径 | 用途 | 管理方式 |
| --- | --- | --- |
| `uisrc/01_rtl/` | 顶层、ADC/JESD、器件配置、SPI 等 RTL | Git；保持现有路径 |
| `uisrc/02_sim/` | 当前为空的历史预留目录 | 不作为回归入口 |
| `uisrc/03_ip/ui_FDMA/` | FDMA 自定义 IP、接口 XML 和打包元数据 | Git；是 XPR 的 IP repository |
| `uisrc/04_pin/` | ADC、DDR、PCIe、CDC 和 I/O 约束 | Git |
| `uisrc/05_fdma/` | FDMA 模块、AXI RAM 模型及测试 | Git；仍被回归使用 |
| `uisrc/06_ddr4_capture/` | 活动窗口采集链及保留的历史采集模块 | Git；不能按未加入 XPR 直接删除 |
| `project_1.srcs/` | BD、XCI、FIR 系数、IQ 解调 RTL 和仿真源 | Git；目录名不表示可再生缓存 |
| `project_1.gen/.../system/hdl/system_wrapper.v` | 当前 XPR 直接引用的 BD wrapper | Git 特例，必须保留 |
| `ip_repo/axi_lite_reg_1_0/` | AXI-Lite 寄存器自定义 IP | Git；另一个 IP repository |
| `verification/` | 回归测试、模型、静态检查及验证记录 | Git |
| `fir.coe`、`iq_fir_i.mif` | 根目录历史系数/初始化文件 | 继续保留；未据未列入 XPR 判为无用 |

`capture_run_control`、`continuous_capture_writer`、`fdma_block_rw` 等仍参与旧协议/边界回归。规格和 WaveDrom 文件继续与对应 RTL 放在一起。

## 新增管理入口

| 路径 | 内容 |
| --- | --- |
| `scripts/recorded_builds/pcie_led_spi4_20261124/` | 已使用构建脚本的原样快照及来源哈希；不是可直接换目录执行的一键构建工具 |
| `releases/` | 发布索引、文件清单、校验值；本版 `board_files/` 包含配套 BIT/LTX/BIN，`host_files/` 包含上位机和运行库 ZIP；`artifacts/` 下的本机完整包不提交 Git |
| `archive/` | 历史资料目录索引及移动汇总；`local/` 下的原始资料不提交 Git |
| `docs/` | 工程结构与维护说明 |

## 本轮保留原位的目录

`_report/` 中含发布文件、完整日志、构建脚本原件、源码快照和后续构建引用的 checkpoint。新版构建脚本还使用 `_report/cdc_dci_20261123/output/H7_DAS_window_cdc_dci_20261123_routed.dcp` 作为布线参考，原路径保留。

`ddr4_test/` 通过 `../uisrc/06_ddr4_capture/` 引用五个共享 RTL 文件；旧 XCI 中还留有 `ddr4_test.gen/` 输出路径。归档这两个目录之前，需要成套保存依赖或修改并验证旧工程路径。本轮没有移动它们。

`project_1.cache/`、`project_1.sim/`、`project_1.runs/`、`project_1.gen/`、`project_1.ip_user_files/`、`project_1.hw/`、`.Xil/`、`xsim.dir/` 继续原位保留。没有通过“名字像生成目录”来判定可以无条件删除。

## 后续清理顺序

1. 将需要长期保存的发布包、DCP 和验证证据备份到工程目录之外；Git 不包含这些文件。
2. 关闭 Vivado/xsim，确认缓存里没有仅存的网表或调试结果；先在隔离工作目录验证 IP 输出能够再生。
3. 再清理确认可再生的缓存/仿真产物。保留 wrapper，保留仍被脚本引用的 checkpoint。
4. 如要重排 RTL 目录，单独处理 XPR、BD/IP 元数据、相对路径与回归脚本，并运行相应功能检查。不要与缓存删除混在一次修改中。

本轮以可恢复归档和明确入口为目标，没有减少构建缓存占用，也未重排活动源码。
