# H7 KU5P 采集工程

活动工程为本目录的 [project_1.xpr](project_1.xpr)，顶层 `top`，器件 `xcku5p-ffvb676-2-i`。最近一次完整构建使用 Vivado 2026.1。开发约定见 [AGENTS.md](AGENTS.md)。

ADC/JESD 与解调链持续运行，J8 外部同步触发 CHA 窗口采集。默认保存 125 MS/s 幅度/相位（窗口内四取一，时长不变），也可选择原始 CHA；两种模式共用 FIFO、DDR4 环形缓冲和 PCIe Gen3 ×8 通道。完整寄存器、时序和主机协议以 [采集合同](uisrc/06_ddr4_capture/README.md) 为准。

当前源码已增加完整 64 位计数、冻结状态快照和独立会话初始化，幅相状态协议为 6、原始状态协议为 5，会话快照接口为 2；见 [会话协议](docs/SESSION_PROTOCOL_20261202.md)。此前发布 BIT 不包含这些功能，本次尚未生成新 BIT。

125 MS/s 修改与验证范围见 [四倍抽取验证记录](verification/POLAR_DECIMATION_VALIDATION_20261202.md)。采集、FIR 和 CORDIC 时钟保持不变，未修改 IP 配置或 XDC。

## 常用入口

| 工作 | 入口 |
| --- | --- |
| 打开活动工程 | [project_1.xpr](project_1.xpr) |
| 阅读软硬件协议 Word | [1.1版完整协议](docs/H7_DAS_Software_Hardware_Protocol_20261202.docx)；[版本与文本说明](docs/README.md) |
| 查找源码、IP、约束和测试 | [目录说明](docs/PROJECT_LAYOUT.md) |
| 查找最新烧录包及配套文件 | [发布索引](releases/README.md) |
| 查看构建脚本和回归入口 | [脚本说明](scripts/README.md) |
| 查找旧资料或恢复原路径 | [归档索引](archive/README.md) |
| 查看此次整理检查结果 | [2026-11-26 整理记录](verification/PROJECT_ORGANIZATION_20261126.md) |

## 当前发布状态

最新已记录构建为 **PCIe LED / 可选原始 CHA / SPI x4**，源码提交 `3b3f295103dc2ea1babd7a6f06182456eb1cc01d`，发布标识 `pcie_led_spi4_20261124`。标识沿用任务启动日期，BIT 文件头的实际生成日期为 **2026-11-25**。

[构建记录](verification/PCIE_LED_SPI4_BUILD_20261124.txt)记录了完整综合、实现和文件导出通过；WNS 为 +0.100 ns，WHS 为 +0.002 ns。**尚无该版本的上板、Flash 烧写或掉电启动验证记录。** 原生严格 RTL 风格门禁也未全部通过，不能将构建完成理解为全部验证完成。

原始输出和实现证据继续保存在 `_report/bitstream_pcie_led_20261124/`；发布入口提供经过 SHA-256 校验的上板包副本和受 Git 管理的清单。二进制包、完整报告及归档资料不在 Git 中，仅克隆仓库不会取得这些本机文件。

## 验证入口

在工程根目录运行以下独立静态/数学检查：

```powershell
python -X utf8 verification/verify_axi_lite_reg.py
python -X utf8 verification/window_capture_model.py
```

窗口回归入口为 [run_window_checks.py](verification/run_window_checks.py)。需要 Vivado/xsim、真实 XPM 和与当前 FIFO 配置匹配的真实仿真网表：

```powershell
python -X utf8 verification/run_window_checks.py --vivado E:/2026.1/Vivado --fifo-netlist <真实fifo_256x512_sim_netlist.v的路径>
```

整理时该脚本的默认 FIFO 网表路径不存在，因此不能省略此前提直接宣称可运行。历史记录曾使用 `D:/vbuild/H7_20261122/` 的网表；使用前应检查其存在性和配置一致性。不要改用行为 FIFO 代替这项回归。

## 目录管理原则

- 活动源码、XPR、BD、IP、约束及回归文件保留原位置；公开接口、层次和时序行为未因目录整理改变。
- `project_1.gen` 中的 `system_wrapper.v` 是已跟踪的直接依赖，不能整体删除该目录。
- `_report` 保留历史证据和构建依赖，不能按“日志目录”整体清空。
- `ddr4_test` 是旧测试工程，仍通过 `../uisrc` 引用共享源码，不能只移动该文件夹。
- 构建产物清理应先确认发布文件有独立备份、相关工具已关闭、必要 IP 可重新生成；本轮未执行缓存删除或重新构建。
