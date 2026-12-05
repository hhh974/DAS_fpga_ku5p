# H7 KU5P 采集工程

**本分支为双偏振 RAW 工程：`DATA_MODE=2`，X=CHA、Y=CHB，会话接口 3。**
打开本工作树的 `project_1.xpr`。接口、重建步骤与旧主机兼容性见
[双偏振工程说明](docs/POLARIZATION_XY_ENGINEERING.md)，完整构建结果见
[整片构建记录](verification/POLARIZATION_XY_FULL_BUILD_20261205.md)，配套文件见
[双偏振 BIT/LTX 发布包](releases/raw_xy_20261205/README.md)。
下文的 125 MS/s BIT/主机发布包是历史版本，不包含本分支双路功能。

活动工程为本目录的 [project_1.xpr](project_1.xpr)，顶层 `top`，器件 `xcku5p-ffvb676-2-i`。最近一次完整构建使用 Vivado 2026.1。开发约定见 [AGENTS.md](AGENTS.md)。

ADC/JESD 与解调链持续运行，J8 外部同步触发窗口采集。默认保存 CHA 的 125 MS/s 幅度/相位（窗口内四取一，时长不变），模式 1 保存原始 CHA，模式 2 保存交织的 CHA/CHB；三种模式共用 FIFO、DDR4 环形缓冲和 PCIe Gen3 ×8 通道。最新接口以 [双偏振工程说明](docs/POLARIZATION_XY_ENGINEERING.md) 为准。

当前源码使用完整 64 位计数、28 字冻结快照和独立会话初始化。CAP1 协议为幅相 6、单路 RAW 5、双路 RAW 7；会话快照接口为 3。历史 [会话协议 2](docs/SESSION_PROTOCOL_20261202.md) 和 [125 MS/s 发布包](releases/polar_125m_spi4_20261203/README.md) 保留用于旧版本，不能作为本分支配套位流或 V3 客户端。

历史 125 MS/s 修改与验证范围见 [四倍抽取验证记录](verification/POLAR_DECIMATION_VALIDATION_20261202.md)。本分支继续保留采集、FIR 和 CORDIC 时钟；新增接口、FIFO 计数和调试探针的 IP 配置变更见双偏振验证记录。

## 常用入口

| 工作 | 入口 |
| --- | --- |
| 打开活动工程 | [project_1.xpr](project_1.xpr) |
| 阅读当前 V3 接口 | [双偏振工程说明](docs/POLARIZATION_XY_ENGINEERING.md) |
| 阅读历史 V2 协议 Word | [1.1版完整协议](docs/H7_DAS_Software_Hardware_Protocol_20261202.docx)；[版本与文本说明](docs/README.md) |
| 查找源码、IP、约束和测试 | [目录说明](docs/PROJECT_LAYOUT.md) |
| 查找最新烧录包及配套文件 | [发布索引](releases/README.md) |
| 查看构建脚本和回归入口 | [脚本说明](scripts/README.md) |
| 查找旧资料或恢复原路径 | [归档索引](archive/README.md) |
| 查看此次整理检查结果 | [2026-11-26 整理记录](verification/PROJECT_ORGANIZATION_20261126.md) |

## 历史发布状态

上一版完整构建为 **125 MS/s 幅相 / 会话接口 2 / SPI x4**，源码提交 `523d4a55e02a121b204a8dfc6e5a4a32efb590f9`，发布标识 `polar_125m_spi4_20261203`。BIT 头实际生成时间为 `2026/12/03 04:15:01`。

[构建记录](verification/POLAR_125M_SPI4_BUILD_20261203.md)记录了完整综合、实现和文件校验通过；WNS `+0.100 ns`，WHS `+0.002 ns`。本轮检查修复了 INIT/FIFO 复位组合路径的 CDC-10，修复后真实 FIFO 仿真及最终 CDC 检查通过。**尚未下载硬件或验证 Flash 启动。** 原生严格风格门禁未全部通过，外部引脚时序和实际采集性能仍需上板确认。

约 10 km 可从 50000 源点/100 μs 开始验证，幅相输出 12500 点；默认仍是 5000 源点/10 μs。配套文件、完整 Qt 运行目录及上板步骤见 [发布入口](releases/polar_125m_spi4_20261203/README.md)。

本分支已包含配套 [BIT、LTX 和 SPIx4 BIN](releases/polar_125m_spi4_20261203/README.md#上板文件) 及 [Windows x64 上位机和完整运行库 ZIP](releases/polar_125m_spi4_20261203/host_files/H7_CaptureControl_125M_20261203_windows_x64.zip)，分别位于本版发布目录的 `board_files/` 和 `host_files/`，附 SHA-256 校验表。上位机 ZIP 完整解压后运行 `host_capture_control/capture_control.exe`，连接板卡需另行安装 XDMA 驱动。DCP、完整报告及原始完整上板包仍仅保存在本机 `artifacts/` 和 `_report/b5/`。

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

先按 [双偏振工程说明](docs/POLARIZATION_XY_ENGINEERING.md) 生成当前 FIFO 的综合仿真网表；历史无计数端口的网表不适用于本分支。不要改用行为 FIFO 代替这项回归。

## 目录管理原则

- 活动源码、XPR、BD、IP、约束及回归文件保留原位置；公开接口、层次和时序行为未因目录整理改变。
- `project_1.gen` 中的 `system_wrapper.v` 是已跟踪的直接依赖，不能整体删除该目录。
- `_report` 保留历史证据和构建依赖，不能按“日志目录”整体清空。
- `ddr4_test` 是旧测试工程，仍通过 `../uisrc` 引用共享源码，不能只移动该文件夹。
- 构建产物清理应先确认发布文件有独立备份、相关工具已关闭、必要 IP 可重新生成；本分支保留原工程的缓存与历史产物。
