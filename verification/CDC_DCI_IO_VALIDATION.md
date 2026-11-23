# CDC、DCI、I/O 约束与 ILA 文件核对

日期：2026-11-23。目标：`xcku5p-ffvb676-2-i`，Vivado 2026.1。活动源码在 D:/vivado_project/H7_KU5P，隔离构建在 D:/vbuild/H7_20261122。

## 修改边界

- `clk_freq_meter`：Gray 编码在源域寄存；三级同步器显式标记 ASYNC_REG/SHREG_EXTRACT，避免 SRL 实现。保留原计数窗口、公开接口和复位语义。
- `window_capture_writer`：武装/正在采集的组合状态先在 ADC 源域寄存，再进入现有 UI 同步器。仅状态观察增加一拍 ADC 延迟；窗口边界、STOP 行为、样点排列、FIFO/FDMA 和主机邮箱合同保持。
- `ddr_dci_startup`：独立 100 MHz 板钟产生约 320 ns 的 DCIRESET 启动脉冲，等待 LOCKED 三级同步后释放 MIG 高有效复位。顶层 BD 的 `sysrst_n` 实际为 ACTIVE_HIGH。
- JESD 与板钟之间使用有界的 datapath-only 约束，避免原异步时钟组覆盖 IP 的 CDC 最大延迟约束；频率计增加 3 ns bus-skew 约束。
- PERST# 按异步复位输入约束；LMK RESET 按持续电平异步复位输出约束。J8 仅豁免首级同步器输入。
- 两个 SPI 输出增加生成时钟、器件建立/保持约束和经协议仿真检查的输出多周期关系，放在仅用于实现、LATE 顺序处理的 `IO_TIMING.xdc`，待 Clocking Wizard 的 OOC 网表合并后计算完整时钟关系。未修改 SPI 控制器 RTL。

## SPI 时序合同

两个实际实例均为 100 MHz 控制时钟、10 MHz SCLK、CPOL=0/CPHA=0、24 bit 写事务。真实 `ui_spi_tx` 仿真验证首位、交替数据位、末位、CS 和 SCLK 脉宽，建立/保持至少 50 ns。

| 对象 | 器件 setup/hold | XDC max/min | 依据 |
| --- | --- | --- | --- |
| ADC SDIO | 4 / 2 ns | 9 / -7 ns | AD9694/YXW9694 SPI 表 |
| ADC CS | 2 / 2 ns | 7 / -7 ns | 同上 |
| LMK SDIO | 10 / 10 ns | 15 / -15 ns | LMK04828 SPI 表 |
| LMK CS | 10 / 30 ns | 15 / -35 ns | 同上 |

表中额外的 5 ns 是数据/片选相对 SCLK 的板级走线偏斜设计预算，不是测量结果。板卡应满足该预算。时钟源周期必须为 10 ns；修改 SPI 分频/模式后必须重新评估约束。对四个数据/CS 输出采用 source-clock setup=5、hold=8，要求实际 STA 的 setup 边沿关系为 50 ns、hold 为 -40 ns。该关系仅用于输出口，不放宽控制器内部逻辑。

SYSREF 输入与两路 ADC SYNC 输出的板端到达时间/相位尚未确认；没有填入零延迟，也没有以 false-path 或 waiver 隐藏它们。SYSREF 时序不能由 ADC 手册中 ADC 自身的输入建立/保持时间推算成 FPGA 的到达时间。当前保持为待完成的板级时序项。

用户于本次工作中确认 SYSREF 暂无测量，先保留待确认。两路 ADC SYNC 也保留真实的未约束提示，不将其未经核实地归为异步例外。

## 已执行的独立仿真

| 验证 | 实际结果 |
| --- | --- |
| 外部窗口回归，真实 XPM 与 FIFO 网表 | 五种模式通过，覆盖窗口、延迟、STOP、丢样/溢出、环满与 ACK |
| `tb_window_config` | 通过 |
| `tb_axi_lite_reg` | 通过 |
| `tb_fdma_window_boundary` | 通过 |
| `tb_continuous_ring` | 通过，保留旧连续模式回归 |
| `verify_axi_lite_reg.py`、`window_capture_model.py` | 通过 |
| `tb_ddr_dci_startup` | 使用真实 UNISIM DCIRESET；启动脉宽、等待锁定、无重复复位、锁定丢失/恢复均通过 |
| `tb_clk_freq_meter_cdc` | 完整 2^24 周期窗口，检查 8,388,614 次 Gray 边沿；输出 32768，通过 |
| `tb_spi_output_timing` | 32 次交替字事务；24 bit 位序及 50 ns 最小建立/保持/时钟脉宽均通过 |

日志位于 `_report/cdc_dci_20261123/`，分为 window_checks、freq_sim、spi_sim 以及 DCI 的 compile/elaborate/simulate 日志。`run_window_checks.py` 已加入三个新用例，今后可统一运行；上述本次结果来自窗口套件和三个独立用例的实际执行，不冒充为更新后统一入口的再次运行。

## 原生技能检查边界

按 readable-verilog-generator 执行了 strict generated-deliverable gate。四个修改模块的 parser/compile 检查通过；完整原生风格门禁未通过，不能标记为 delivery_ready。已有模块的命名、注释、格式、组合锥等规则仍有历史问题，新 DCI 模块也未达到其通用风格配置。DCIRESET 接口另由工具从真实 UNISIM 提取用于静态端口检查；这个接口文件没有用于仿真。

这些结果与本地 xsim、综合、布局布线的实际证据分开记录。没有为满足通用风格规则改名项目公开接口、改变流水或执行自动多目标 always 拆分。指定的 WaveDrom 渲染依赖缺失；新增规范保留 WaveJSON 与文字时序，没有伪造渲染成功。

原生八项门禁状态如下；`not_requested` 仅表示没有经该门禁调用外部工具，实际执行的独立 xsim/Vivado 结果见其他小节。

| 模块 | compile | ast | readability | comment | naming | profile | testbench | toolchain |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| clk_freq_meter | passed | failed | failed | failed | failed | failed | not_requested | not_requested |
| ddr_dci_startup（真实原语接口） | passed | failed | failed | failed | failed | failed | not_requested | not_requested |
| window_capture_writer | passed | failed | failed | failed | failed | passed | not_requested | not_requested |
| top | passed | failed | failed | failed | failed | failed | not_requested | not_requested |

## 构建结果

修复版顶层综合完成，0 Error、0 Critical Warning。结构审计确认源 Gray 寄存器与 g1/g2/g3 各 32 个实际触发器，三级同步器均保留 ASYNC_REG；两个状态源寄存器及 DCIRESET 各一实例。

修复版完成布局布线。以下结果来自同一个 routed design，不是未布线估算：

| 检查 | 最终结果 |
| --- | --- |
| 全部可布线网络 | 193,267 / 193,267，布线错误 0 |
| Setup | WNS +0.100 ns，TNS 0，失败端点 0 |
| Hold | WHS +0.002 ns，THS 0，失败端点 0 |
| Pulse width | WPWS 0.000 ns，失败端点 0 |
| Bus skew | 25 条报告路径，最小余量 +2.430 ns，无违例 |
| CDC | Critical 从原版 34 降为 0；仍有 CDC-6 Warning 6、CDC-15 Warning 1062，以及 Info 项 |
| DDR DCI | DCIRST-1 从原版 26 降为 0 |
| 最终 DRC | 无 Error / Critical Warning；普通 Warning / Advisory 保留在原始报告中 |
| 方法学 TIMING-24 | 原 4 条 max-delay 被覆盖告警消除 |

增量路由初始化曾产生一条 `Route 35-4475` Critical Warning（4 个全局时钟的 placer guidance 不完整）。路由器随后重新计算时钟拓扑，最终路由报告无错误；对全部 30 个 BUFG 输出网络另行核对，26 个为 ROUTED，4 个为无负载的 MIG `addn_ui_clkout1..4`。不能把这次运行描述为“全程零 Critical Warning”，也没有依据把初始化提示中的 4 个网络与这 4 个空载网络对应起来。

四个 SPI 数据/CS 输出的最终 setup REQUIREMENT 均为 50.000 ns，hold REQUIREMENT 均为 -40.000 ns：

| 输出 | Setup slack / ns | Hold slack / ns |
| --- | --- | --- |
| AD9694_SPI_CS | +40.788 | +32.204 |
| AD9694_SPI_SDIO | +39.145 | +31.890 |
| LMK04828_SPI_CS | +33.021 | +4.091 |
| LMK04828_SPI_SDIO | +33.504 | +23.756 |

I/O 告警尚未全部关闭。`TIMING-18` 仍有 7 条：SYSREF 输入、两路 ADC SYNC 输出，以及四个 SPI 数据/CS 输出。后四条提示相对根时钟 `sys_clk_100m` 缺失延迟，但实际 SPI 寄存器由 `clk_100m_clk_wiz_0` 驱动，STA 已按各自转发 SCLK 计算上述有效 max/min 路径。`check_timing -verbose` 未把这些 SPI 输出列为缺失/部分输出延迟；显式从根时钟到这四口查询也没有时序路径。独立重跑 TIMING-18 仍得到 7 条，因此保留这项方法学与实际路径报告不一致的问题及证据，不用额外零延迟、false-path 或 waiver 消掉消息，也不据此断言工具有 bug。

`check_timing` 的高优先级未约束端口为 SYSREF、两路 ADC SYNC 和 MIG 的 `ddr4_rtl_0_reset_n`。MIG reset_n 是 IP 产生的异步初始化复位，保留 IP 原生约束，没有为它编造同步输出延迟。无未约束内部端点、无未定义时钟、无部分输入/输出延迟、无组合环。时序汇总的“All user specified timing constraints are met”只覆盖已建立的约束，不等于上述外部时序合同全部完成。

最终报告与导出脚本保存在 `_report/cdc_dci_20261123/`；修复版输出目录为其中的 `output/`，文件名前缀 `H7_DAS_window_cdc_dci_20261123`。`verify_repaired_artifacts.py` 对源码哈希、最终时序、CDC/DCI、全局时钟布线及 bit/LTX 的调试核 UUID 做独立核对，生成 `build_info.json` 与 `SHA256SUMS.txt`。文件生成结果以该核对记录为准，不以仅出现文件名为成功依据。

2026-11-23 13:35，Vivado 报告 `Bitgen Completed Successfully`，修复版 bit/LTX 已生成；随后独立文件核对为 PASS。两个文件从同一份已布线的活动设计导出，D 盘与隔离构建的七个本次修改 RTL/XDC 文件哈希一致。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| `H7_DAS_window_cdc_dci_20261123.bit` | 15,431,333 | `af98e3b265fe47f96d310d0d3ef8de2b40fedc4af9fe79187630e51343f20f42` |
| `H7_DAS_window_cdc_dci_20261123.ltx` | 96,119 | `71b8f14bf4653c45d3d3957a45f7fb70bdb67fd57b761ca254ca24f8f2762f67` |
| `H7_DAS_window_cdc_dci_20261123_routed.dcp` | 100,334,656 | `a62abcc8c3ff6ce3dca914501d25bf4f5798c5ce854e0348636a0dae2361530b` |

本次沿用既有 ILA 结构，调试核 UUID 和探针映射未变，因此新导出的 LTX 与原版 LTX 内容相同；bit 文件已改变。交付时仍将各自同名 bit/LTX 放在同一目录，便于选择和追溯。报告导出脚本在最终审阅中增加过只读诊断；清单中的脚本哈希表示保留下来的最终版本，不能据此声称每一条诊断都来自最初加载的脚本字节。RTL/XDC 身份与同一活动设计导出的来源已单独核对。

完整实现批处理于 13:37 结束，进程退出码为 0，状态为 `route_design Complete!`。本次流程在 route_design 的 POST 脚本中执行探针和 bit 导出，因此不能仅凭 Runs 界面是否到达默认 write_bitstream 步骤判断文件是否已生成。修复源码已记录在本地提交 `dd877ba`；独立核对也将七个文件与当前 Git 版本逐项比较（仅归一化 CRLF/LF）。

## 原 bit 对应的探针文件

原 bit 未修改，其 SHA-256 为 `a679520f5ca627ce3e8848be5efff1f969e005914e7a6055340f7974c0a78f7d`。

- 原 bit：`_report/bitstream_20261122/output/H7_DAS_window_04f3ca1.bit`。
- 匹配 LTX：同目录 `H7_DAS_window_04f3ca1.ltx`，96,119 字节；SHA-256 `71b8f14bf4653c45d3d3957a45f7fb70bdb67fd57b761ca254ca24f8f2762f67`。
- 原始 routed checkpoint 已保留为同目录 `H7_DAS_window_04f3ca1_routed.dcp`。
- 从原 checkpoint 执行 `write_debug_probes -no_partial_ltxfile -force ...`，避免自动 partial-LTX 导出在本机出现的大量内存占用。两个 ILA 与 DDR 调试核 UUID 都与原 checkpoint 一致。
- `ila_data` UUID：`0FBDD8CE15405F8CA0B9A44A853647CD`。
- `u_ila_ddr4` UUID：`7C24579BE2685C0F93C354F50D3EE209`。
- DDR debug UUID：`99FE830C40A45F5AA99832F04E784FE0`。

旧版仍含原告警。修复版必须使用自己同次实现导出的 bit/LTX，不混用不同构建的文件。

## ILA 上板观察入口

Hardware Manager 的 Program Device 中同时选择同名 `.bit` 和 `.ltx`，下载后 Refresh Device。当前工程启用了 WITH_ADC_ILA，包含 `ila_data` 和 `u_ila_ddr4`，以及 MIG 调试核。

1. `ila_data` 先 Run Trigger Immediate：观察 CHA 原始样点、`cha_iq_valid`、`cha_polar_valid` 及幅相数据。算法持续运行，不需要先发 START。
2. `u_ila_ddr4` 先确认 `ddr4_calib=1`、`ui_rstn=1`，错误标志为零。它们在原始 probe0 总线中的位置分别为 bit11、bit10。
3. 通过 PCIe 主机发 START，先武装 ILA，再输入 J8 外部上升沿。可用 `fdma_wareq` 上升沿或 `st_capture_active=1` 触发，观察地址、写入拍数及 `st_frame_wr_cnt`。默认 5000 样点窗口应对应 20,000 字节、625 个 256 bit beat，完整写完后帧计数增加。
4. 仅连接 JTAG 时可检查 ADC/算法和 DDR 校准；当前设计 START 来自 PCIe AXI-Lite，单独输入 J8 脉冲不会启动未武装的窗口采集。

当前 MIG 配置下，DDR UI 时钟的实际 STA 周期为 3.333 ns（300 MHz），JESD 为 250 MHz；旧 RTL 中的 333.25 MHz 注释属于历史配置。频率计 `clk_ratio` 稳态应约为 54613，每约 55.9 ms 更新。复位后首个测量窗口应丢弃；开始观察时为零或首个结果有偏差，不能直接据此判断 ADC 时钟故障。

DDR ILA 的原始 probe0：bit15 环满、bit14 ACK 错误、bit13 邮箱读超时、bit12 邮箱写超时、bit11 DDR 校准完成、bit10 UI 复位释放、bit9 采集活动、bit8 FIFO 溢出、bit7 缺样、bit6 写超时、bit5 写请求、bit4 写 valid、bit3 写 ready、bit2 写 busy、bit1:0 写端状态。LTX 通常会显示拆开的信号名，无需手工解码整个拼接总线。

## 参考依据

- [AMD UG974：DCIRESET](https://docs.amd.com/r/en-US/ug974-vivado-ultrascale-libraries/DCIRESET)。
- [AMD UG949：时钟组与 CDC 约束](https://docs.amd.com/r/2021.1-English/ug949-vivado-design-methodology/Defining-Clock-Groups-and-CDC-Constraints)。
- [AMD UG835：write_debug_probes](https://docs.amd.com/r/2023.2-English/ug835-vivado-tcl-commands/write_debug_probes)。
- 板卡资料内 LMK04828 手册 PDF 第 25 页、AD9694 PDF 第 11 页、YXW9694 V1.3 PDF 第 13 页 SPI 参数表，已核对表格图像。

本次没有下载 bit 到板卡，没有进行 DDR 实际校准、PCIe 枚举、C2H 或 ILA 硬件采样验证。
