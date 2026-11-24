# 可选原始 CHA 数据上传：实现与验证记录

日期：2026-11-24。工程：`D:/vivado_project/H7_KU5P/project_1.xpr`。分支：`feature/raw-adc-upload`，基线：`3ccc273`。基线归档：`_report/raw_adc_20261124/baseline_3ccc273.zip`。

本版本已通过下述功能仿真、BD/IP 接口检查、顶层 RTL 展开及两个模块的独立综合。原生技能严格门禁未全部通过，详见后表；本次没有生成 bitstream、运行完整工程布局布线或上板测试。

## 功能合同

- 默认仍为 CHA 幅度/相位。新增 AXI-Lite 偏移 `0x14 DATA_MODE`：0=幅相，1=原始 CHA，其余值返回 SLVERR。已映射 XDMA 用户 BAR 的主机访问此偏移，不再叠加 `0x40000000`。
- 原始模式直接取 `jesd_rx_unpack` 输出的 `cha_sample0/1` 和对齐后的 `adc_data_valid`。算法继续运行，但原始存储路径不依赖算法的 valid。sample0/1 是同一 CHA 的相邻时刻。
- 14 位补码符号扩展为 16 位，小端、按时间递增存储。每个 DDR 拍为 32 字节，先到样点在低位。
- 模式、窗口长度和触发延迟随 START 原子锁定，经 host→UI→ADC 的 XPM 握手送达。只有配置确认后才武装；不改变既有 J8 外部同步和 STOP 收尾规则。
- 改变模式或窗口长度，必须先 STOP，等 busy=0，并通过 C2H 读完所有旧帧、推进 ACK。busy 或仍有未读帧时的非法修改返回 SLVERR，不改变旧值。UI 配置端也独立复核旧帧已消费。
- `0x14` 读回的是配置值；`STATUS.bit14` 是最近成功提交的模式，STOP 后保持。状态邮箱 flags.bit14 同样表示已提交的 raw 模式。幅相状态协议保持2，原始模式使用协议3；ACK 格式仍为 ACK1/version1。
- 原始模式的 `stride = ceil(N/16)*32`，有效长度 `N*2`；幅相仍为 `N*4`。数据区继续使用 `0x00100000..0x7FFFFFFF`，累计游标、环尾回卷和不覆盖未读帧的策略保持。

| 窗口 | 有效样点 N | 幅相槽字节/拍数 | 原始有效字节 | 原始槽字节/拍数 | 原始尾部补零 |
| --- | ---: | --- | ---: | --- | ---: |
| 最小16 ns | 8 | 32 / 1 | 16 | 32 / 1 | 16字节 |
| 32 ns | 16 | 64 / 2 | 32 | 32 / 1 | 0 |
| 48 ns | 24 | 96 / 3 | 48 | 64 / 2 | 16字节 |
| 默认10 µs | 5000 | 20000 / 625 | 10000 | 10016 / 313 | 16字节 |
| 最大502.4 µs | 251200 | 1004800 / 31400 | 502400 | 502400 / 15700 | 0 |

主机需要保存本轮 START 的 N 快照，按 stride 定位帧、只解析前 N 个 int16。对齐后的 stride 不能唯一反推 N。旧的仅支持幅相协议2的上位机需要增加协议3解析；本次没有修改 Qt/PC 上位机软件。

## 功能仿真

工具为本机 Vivado 2026.1 的 xvlog/xelab/xsim。使用真实 XPM CDC 源文件和既有 `fifo_256x512` 仿真网表。窗口系统测试的 FDMA 接收端是可施加反压和故障的行为模型；它不等同于真实 DDR4 或 PCIe 硬件。

在工程根目录执行：

```powershell
& 'D:/Python/Python313/python.exe' -X utf8 verification/run_window_checks.py --suite all --fifo-netlist D:/vbuild/H7_20261122/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output _report/raw_adc_20261124/simulation
```

退出码0，所有编译、展开和仿真步骤通过。总日志：`_report/raw_adc_20261124/simulation_console.log`；逐项日志在 `simulation/<testbench>/` 下。

| 检查 | 结果与覆盖 |
| --- | --- |
| `tb_window_capture` mode0 | PASS：19帧、237693个DDR拍逐拍比对。幅相→原始→幅相、符号扩展、末拍补零、未选源valid无效、8/16/24/5000/251200点、延迟、STOP、模式写保护、环满/ACK/回卷 |
| mode1 / mode5 | PASS：幅相/原始窗口内所选源缺拍，坏帧不发布 |
| mode2 / mode6 | PASS：真实FIFO溢出、排空已承诺写事务，坏帧不发布 |
| mode3 / mode7 | PASS：FDMA无进展超时，恢复后收尾且不发布坏帧 |
| mode4 / mode8 | PASS：已开始FDMA传输后源缺拍，完成已承诺长度且不发布坏帧 |
| `tb_window_config` | PASS：12种完整2 GiB配置几何、最大延迟、32位公开游标回卷；START后改变主机配置不能影响已锁定载荷；未读旧帧时UI独立拒绝模式/长度改变 |
| `tb_axi_lite_reg` | PASS：默认模式、合法切换、非法枚举/保留位、WSTRB合并/零使能、busy/未消费保护、AR快照及R通道反压；原START/STOP/窗口参数回归 |
| `tb_fdma_window_boundary` | PASS：真实ui_FDMA与AXI RAM模型的窗口边界回归 |
| `tb_continuous_ring` | PASS：旧连续路径和旧协议兼容回归 |
| `tb_ddr_dci_startup` | PASS：既有DCI启动逻辑回归 |
| `tb_clk_freq_meter_cdc` | PASS：既有完整2^24计数窗回归 |
| `tb_spi_output_timing` | PASS：既有32个SPI字的输出时序回归 |
| `window_capture_model.py` | PASS：既有几何、容量、点数与延迟边界模型 |

`verify_axi_lite_reg.py` 已增加 raw 端口/IP-XACT/BD/顶层数据源及两种槽布局的静态核对，并在修改后单独执行通过。它是静态检查，不替代上述仿真。

## 工程集成与综合证据

执行脚本和日志均保存在 `_report/raw_adc_20261124/`：

- `update_bd.tcl` / `.log`：更新自定义寄存器 IP core_revision=7，增加 `capture_raw_adc` 和 BD 外部输出 `capture_raw_adc_0`；实际完成 `validate_bd_design`、输出产品生成及 wrapper 更新，退出码0。
- `refresh_ip_metadata.tcl` / `.log`：更新最终 IP 源文件校验信息。Vivado 确认 IP 为当前版本、BD 已验证、输出产品为最新；无新综合或实现任务。
- `elaborate_synthesize.tcl` / `.log`：顶层 `synth_design -rtl -top top` 通过；同时独立综合 `window_capture_writer` 和 `capture_window_config`，退出码0。
- 顶层展开使用当前真实 BD/system.v、wrapper、自定义寄存器包装和项目 RTL；厂商 IP 的未展开部分只使用明确的黑盒接口。窗口写入器独立综合的 FIFO 也为接口黑盒，XPM 使用真实源代码。这些结果证明接口连接和自定义 RTL 可展开/综合，不是完整工程的实现证明。
- 配置模块 CDC 报告中，共23个检查终点为 Safe，Unsafe=0、Unknown=0；18个 ui_clk→host_clk 项为 Warning 级别但仍为 Safe。报告仅覆盖此模块和已定义时钟，不代表整个工程 CDC 全部通过。

| 独立综合模块 | WNS | WHS | WPWS | 失败终点 |
| --- | ---: | ---: | ---: | ---: |
| `window_capture_writer` | +1.733 ns | +0.069 ns | +1.391 ns | 0 |
| `capture_window_config` | +1.386 ns | +0.057 ns | +1.391 ns | 0 |

上表为综合后、布局布线前估计：ADC/host周期4 ns，UI周期3.333 ns。OOC 缺少实际顶层时钟树、I/O 和完整厂商 IP，存在 HD.CLK_SRC 提示；不能用正的 WNS 宣称板级时序收敛。窗口写入器综合还有 `[Project 1-486]` Critical Warning，原因是此独立综合明确以黑盒接口保留 `fifo_256x512`；不能把它表述为无告警的完整综合。写入器旧 `cfg_samples_ui` 端口为保持接口兼容而保留，拍数已改为来自槽跨度，因此其32位无负载告警是已知项。XPM的bus-skew完整实现检查仍需随顶层布局布线执行。

未修改 JESD、DDR4、PCIe 管脚/时钟/器件型号或原有 XDC；XDMA仍为Gen3×8、AXI256位。原来待确认的外部 SYSREF 到达时间等约束不由本功能消除。

## readable-verilog-generator 原生严格门禁

使用已安装技能及项目 AGENTS.md，保留既有公开接口、状态机时序、`u_fifo` / `u_writer` 层次；没有运行已知会改变 START 排队语义的自动多目标 always 拆分。

原生命令形态如下，针对六个修改的RTL分别运行，JSON/Markdown日志位于 `native_gates/`：

```text
python -m scripts.python.validation.generated_deliverable_gate <rtl-file> --json <report.json> --markdown <report.md>
```

每个原生命令退出码均为1。下表的 `compile` 是技能解析/静态证据，不能当作 Vivado 综合证据。

| 模块 | compile | ast | readability | comment | naming | profile | testbench | toolchain | errors / strict warnings |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| capture_window_config | passed | failed | failed | failed | failed | passed | not_requested | not_requested | 1285 / 11 |
| window_capture_writer | passed | failed | failed | failed | failed | passed | not_requested | not_requested | 1049 / 12 |
| capture_ring_manager | passed | failed | failed | failed | failed | failed | not_requested | not_requested | 530 / 1 |
| axi_lite_reg | passed | failed | failed | failed | failed | failed | not_requested | not_requested | 278 / 42 |
| axi_lite_reg_slave_lite_v1_0_S00_AXI | passed | failed | failed | failed | failed | passed | not_requested | not_requested | 445 / 0 |
| top | passed | failed | failed | failed | failed | failed | not_requested | not_requested | 1278 / 36 |

发现项包括格式/注释/命名规则、组合源锥预算和外部接口静态信息不足等，不能概括为全部无关或全部已消除。本版本**不宣称 `delivery_ready`，也不宣称原生严格门禁通过**。保留真实报告，独立列出功能测试与综合结果，不以单一成功日志覆盖失败项。

技能依赖预检记录在 `dependency_preflight.log`：缺少 `erie-remote-ssh` 和指定的 `wavedrom@3.6.1`，本次没有下载或安装依赖。按用户已授权的本地工作流使用现有 Vivado 运行上述验证；没有远程验证。各修改模块的同名规范已更新，原始末拍增加逐周期说明，配置模式提交增加文本/WaveJSON；新增WaveJSON未渲染为SVG，既有控制时序SVG保持。

## 交付边界与后续上板

- 代码和协议已接入 D 盘功能分支；上述功能仿真和模块综合通过，严格样式门禁存在未解决项。
- 没有生成新的 bit/ltx，没有下载 FPGA、验证 PCIe 枚举、执行真实主机C2H或测量采集链吞吐量。此前 `_report/cdc_dci_20261123/output` 的 bit/ltx 不含此功能。
- 同一触发延迟值在原始和幅相模式下不保证对应同一 ADC 输入时刻，因为幅相经过 DSP 流水线。本版本不自动补偿，需要分别标定。
- 上板前需为此提交生成配套 bit/ltx，更新主机协议3解析，再测试正负原始样点、10 µs尾部补零、STOP排空及模式切换。
