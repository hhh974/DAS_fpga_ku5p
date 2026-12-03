# H7 KU5P 采集工程

活动工程为本目录的 [project_1.xpr](project_1.xpr)，顶层 `top`，器件 `xcku5p-ffvb676-2-i`。最近一次完整构建使用 Vivado 2026.1。开发约定见 [AGENTS.md](AGENTS.md)。

ADC/JESD 与解调链持续运行，J8 外部同步触发 CHA 窗口采集。默认保存 125 MS/s 幅度/相位（窗口内四取一，时长不变），也可选择原始 CHA；两种模式共用 FIFO、DDR4 环形缓冲和 PCIe Gen3 ×8 通道。完整寄存器、时序和主机协议以 [采集合同](uisrc/06_ddr4_capture/README.md) 为准。

当前源码已增加完整 64 位计数、冻结状态快照和独立会话初始化，幅相状态协议为 6、原始状态协议为 5，会话快照接口为 2；见 [会话协议](docs/SESSION_PROTOCOL_20261202.md)。配套 BIT/LTX/SPIx4 BIN 与新上位机已生成，见 [本次发布](releases/polar_125m_spi4_20261203/README.md)；旧镜像不兼容。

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

最新已记录构建为 **125 MS/s 幅相 / 会话接口 2 / SPI x4**，源码提交 `523d4a55e02a121b204a8dfc6e5a4a32efb590f9`，发布标识 `polar_125m_spi4_20261203`。BIT 头实际生成时间为 `2026/12/03 04:15:01`。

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

整理时该脚本的默认 FIFO 网表路径不存在，因此不能省略此前提直接宣称可运行。历史记录曾使用 `D:/vbuild/H7_20261122/` 的网表；使用前应检查其存在性和配置一致性。不要改用行为 FIFO 代替这项回归。

## 目录管理原则

- 活动源码、XPR、BD、IP、约束及回归文件保留原位置；公开接口、层次和时序行为未因目录整理改变。
- `project_1.gen` 中的 `system_wrapper.v` 是已跟踪的直接依赖，不能整体删除该目录。
- `_report` 保留历史证据和构建依赖，不能按“日志目录”整体清空。
- `ddr4_test` 是旧测试工程，仍通过 `../uisrc` 引用共享源码，不能只移动该文件夹。
- 构建产物清理应先确认发布文件有独立备份、相关工具已关闭、必要 IP 可重新生成；本轮未执行缓存删除或重新构建。
