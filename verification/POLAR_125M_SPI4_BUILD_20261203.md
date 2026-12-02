# 125 MS/s 幅相 SPI x4 构建与上板前检查

任务开始于 2026-12-02，修复后构建标识为 2026-12-03；功能源码提交 `523d4a55e02a121b204a8dfc6e5a4a32efb590f9`，基线 `f16161bb5921b5997640b706053f084d0b85b04c`。本次在 `D:/vbuild/H7_20261203_cdc` 隔离副本中使用 Vivado 2026.1 完成新的顶层综合、布局布线和导出，通过验证后才将 11 个修复文件推广到活动工程并提交。物理时钟与 IP 配置不变，Flash 属性由隔离构建专用 XDC 设置。BIT 头实际时间为 `2026/12/03 04:15:01`。

## 本次修复

首轮完整链接网表发现会话 INIT/FIFO 复位 CDC-10 Critical：基础复位与同步 INIT 清理经组合门直接进入双时钟 FIFO 的复位路径。b4 构建已主动停止，未发布为合格镜像，也未用时序例外隐藏问题。

新增 capture_adc_reset，由 ADC 域单一寄存器驱动采集复位。基础复位仍可异步拉低，时钟停摆时也能进入复位；释放和同步 INIT 响应在 ADC 边沿更新，增加一个 ADC 周期。会话继续等待清零握手及链路 ready，正常数据流水线、公开接口、START/STOP 和 u_fifo/u_writer 层次不变。

真实配置 FIFO 的独立综合对比复现修复前 1 项 CDC-10 Critical，修复后为 0，明确核对无剩余黑盒。该对比仅是结构证据；最终时序来自下列完整实现。修复后另有 27 项复位边界检查、会话控制及真实 FIFO 集成共 3 个 xsim 场景通过。

## 完整实现和文件验证

| 项目 | 实际结果 |
| --- | --- |
| WNS / TNS | +0.100 ns / 0.000 ns |
| WHS / THS | +0.002 ns / 0.000 ns |
| WPWS / TPWS | +0.000 ns / 0.000 ns |
| setup / hold / pulse 失败端点 | 0 / 0 / 0 |
| 未约束内部端点 / 缺失时钟 / 组合环 | 0 / 0 / 0 |
| 布线 | Fully Routed，30 个全局时钟网实际连接通过 |
| DRC / CDC / 总线偏斜 | 无 DRC Error/Critical、无 CDC Critical、无 skew VIOLATED |
| 观测核 | ila_data 与 u_ila_ddr4 存在，UUID 和全部预期探针布局核对通过 |
| 配置镜像 | BIN 与 BIT 去头后的配置负载逐字节一致，SPIx4，32 MiB Flash，起始 0 |
| 发布完整性 | ZIP CRC、86 个成员与发布副本 SHA-256 回读通过 |

完整报告在 `_report/b5/post_route_*` 及发布包 `verification/`。外部端口延迟缺口与方法学警告仍保留在原始报告，不能把“所有已指定约束满足”理解为所有板外接口都已实测。实际时钟要求保持 ADC 250 MHz、DDR UI 原时钟；没有用降低时钟要求来实现 125 MS/s。

最小 hold 裕量为 +0.002 ns，路径位于生成的 ila_data 内部、mmcm_clkout5 时钟域，裕量较小但正式慢/快角分析通过。WPWS 为 0.000 ns 对应 9 个 PCIe 硬核最小周期检查，其要求分别与实际配置的 2/4/8 ns 周期相等，均为 MET。具体路径和端点保存在构建 JSON 的 `timing_margin_review` 中。

会话寄存器 IP 在 b4 强制重建，本轮复用同源已完成结果并检查实际 DCP 的 232 位命令、640 位响应和 RAW 端口。新顶层综合检查确认会话单元、抽取寄存器、u_fifo/u_writer 及单一 capture_release_adc 寄存器。全部 238 个源码、配置及文档快照文件与暂存/推广版本核对；活动 XPR 只增加新模块入口，旧 BIT 未覆盖。旧 routed DCP 仅作物理参考，本版顶层网表来自本次综合。

## 本次补充仿真与配套主机

| 场景 | xsim 原始结果 | 覆盖版本 |
| --- | --- | --- |
| `b4/reg/tb_axi_lite_reg` | PASS: AXI mode default/read snapshot/WSTRB/illegal/busy/unread guards, 12-bit decode and stalled responses; writes=83 reads=77 starts=4 stops=3 | unchanged module regression before reset repair |
| `b4/reg/tb_clk_freq_meter_cdc` | PASS tb_clk_freq_meter_cdc: ratio=32768, checked_edges=    8388614 | unchanged module regression before reset repair |
| `b4/reg/tb_continuous_ring` | PASS: actual manager initialized ACK/status; host C2H verified two blocks then H2C ACK jumped0->2 through real AMD handshake | unchanged module regression before reset repair |
| `b4/reg/tb_ddr_dci_startup` | PASS tb_ddr_dci_startup: pulse, lock wait, no retrigger, lock loss | unchanged module regression before reset repair |
| `b4/reg/tb_fdma_window_boundary` |  RESULT : PASS | unchanged module regression before reset repair |
| `b4/reg/tb_spi_output_timing` | PASS tb_spi_output_timing: 32 words, 50 ns setup/hold and clock widths | unchanged module regression before reset repair |
| `b4/reg/tb_window_config` | PASS: 15 full-2GiB geometry configurations, maximum delay and cumulative 32-bit cursor wrap | unchanged module regression before reset repair |
| `b4/ten_km_verified/tb_window_capture` | PASS: polar/raw/polar, sign extension, tail zero padding, selected-valid, START mode CDC, mode guards, 8/16/24/5000/251200 samples, STOP, ring/ACK/wrap; frames=21 beats=65161 | unchanged window data path before reset repair |
| `b4/ten_km_verified/tb_window_config` | PASS: 16 full-2GiB geometry configurations, maximum delay and cumulative 32-bit cursor wrap | unchanged window data path before reset repair |
| `b5/sim/tb_capture_adc_reset` | PASS capture ADC reset: 27 checks, INIT edge isolation, stopped-clock assertion and overlap | repaired reset and real-FIFO integration |
| `b5/sim/tb_capture_session` | PASS tb_capture_session coherent counters, nonce, drain rejection, ACK and timeout | repaired reset and real-FIFO integration |
| `b5/sim/tb_session_window` | PASS tb_session_window real XPM FIFO, INIT, unread protection, raw/polar, DDR addresses and stale ACK | repaired reset and real-FIFO integration |

b5 的 3 项是修复后验证；b4 的 9 项覆盖未改动的基础模块、窗口计数和数据通路，未冒充修复后的顶层全量仿真。集成仿真使用真实 XPM/UNISIM 和真实 FIFO 综合网表，其有效 XCI 与当前工程一致。50000 源点对应约 100 μs，幅相输出 12500 点、payload 50000 字节、stride 50016 字节；10 km 集成测试检查 21 帧、65161 个 DDR 数据拍。

基线此前完成的 13 个窗口/会话/配置场景，以及 Qt 52 项测试和 Release 构建，见 [功能验证记录](POLAR_DECIMATION_VALIDATION_20261202.md)。本次核对 15 个主机源码文件与已测试构建逐字节一致，打包 30 个 EXE/DLL；依赖可由本包或 Windows System32 解析，包含 qwindows 插件和 MSVC 运行库。未启动 GUI 或连接 XDMA，驱动仍需目标主机安装。

## 潜在问题复核

- FIR 实际为 I/Q 各 334 抽头，量化系数数值检查通过；相对直流首次 −3 dB 约 11.34 MHz，62.5 MHz 以上最大响应约 −75.75 dB。这是线性 FIR 数值分析，不能代替幅相非线性输出和光学性能实测。
- JESD 的 32/64 位端口告警已追查：配置后的 PHY 网表每路高 32 位为常零，接收核使用低 32 位，静态网表检查没有发现截断有效数据。真实 JESD 建链仍待上板。
- lane1 幅相输入裁剪符合源索引 0、4、8……抽取规则；旧 DDR ACK 读状态裁剪符合 SESSION_MODE；源 valid 缺拍检查仍覆盖被丢弃的周期。ILA 的“无输出”告警由最终调试核和探针检查确认其仍存在。
- 历史 JESD 配置读控制的实际驱动、方法学/约束覆盖和其他告警分析见构建 JSON 的 `review` 及包内证据；未用时序例外隐藏 CDC，唯一功能修复是上述复位寄存。
- 方法学仍保留 24 项 LUT 异步复位提示、1 项 CDC 提示及 7 项端口延迟提示等。DDR DCI 启动复位的单次释放/锁定顺序已按源码和回归复核；四个 SPI 提示针对父时钟，实际外部 SCLK 的 max/min 与 50 ns/−40 ns 边沿关系另有核验。SYSREF 和两路 ADC SYNC 的板外时序仍未补入实测值。不能将这些保留提示理解为已全部消除。
- 布线后 CDC-6 共 5 项：1 项为已有 max-delay/bus-skew 约束的频率计 Gray 总线，另 4 项位于生成的 ILA 控制总线；CDC-15 共 1062 项，位于 JESD/BD/调试 IP 内。全部 1067 条告警的源/目的路径多重集合与上一版布线报告一致。链接报告尚未实现调试核，其计数单独比较；保留完整告警行，未将“无 Critical”写成“没有任何告警”。
- 布线开始时的全局时钟引导告警保留为 `['Route 35-4475']`，涉及的时钟网数量记录为 `[6]`。最终另外核对全部全局时钟网实际布通、整设计 Fully Routed 和时序通过；此项中间告警没有从日志中删除，也未被写成“构建全过程零 Critical Warning”。
- 10 km 请设 50000 源点，默认 5000 源点仍为 10 μs。每帧输出独立，沿光纤的约 0.8 m 栅格不是空间分辨率；同位置振动采样率由触发重复率决定。
- J8 判沿仍使用 4 ns 网格，FIR 理论群延迟为 333 ns，整个 DSP 和光路另有延迟。距离零点、RAW/幅相对齐、跨帧触发抖动须实测。SYSREF/ADC SYNC 板端时序和 SPI 板级偏差仍保留原来的验证边界。

首次 10 km 测试插入位置跳过了既有 32 位游标回卷历史，修正激励顺序后两项通过，未为此改 RTL；失败原件保留在 `_report/b4/ten_km/`。Vivado 端口列表曾在 500 项截断，最终通过真实 DCP 内嵌接口核对完整位宽。

第一次 b5 受限环境 C 编译失败，同一 xelab 命令在允许的执行环境通过，最终 3 项仿真全通过。CDC probe 曾使用不适用的直接 DCP 导入，改用 read_ip 后完成实际 FIFO 对比。复制的 b4 中断运行状态导致首次新 synth run 拒绝启动，只将 synth_1/impl_1/.jobs 备份移开后重新启动；同源已完成 IP 保留。各失败尝试原件均保留，未记为通过。

## 原生技能门禁与独立工具证据

主技能为 readable-verilog-generator。缺少 erie-remote-ssh、readable-script-generator、readable-python-generator 和规定的 wavedrom@3.6.1，未自动安装，未宣称完成原生远程/渲染流水线。规格包含文字、ASCII 时序及 WaveJSON 源码，未渲染规定的 SVG。本次使用用户明确要求的工程既有本地 Vivado 流程。

未改动的四个采集模块沿用原生结果 3760 errors / 38 strict warnings；本次暂存 top 重跑结果 1514 / 42，新复位模块为 34 / 0。原生格式、注释、命名等严格检查未全通过，独立仿真和 Vivado 实现结果另列，不能互相替代。

| 公共门禁 | 未改采集模块 | 修复后 top | 新复位模块 |
| --- | --- | --- | --- |
| compile | passed | passed | passed |
| ast | failed | failed | failed |
| readability | failed | failed | failed |
| comment | failed | failed | failed |
| naming | failed | failed | failed |
| profile | failed | failed | passed |
| testbench | not_requested | not_requested | not_requested |
| toolchain | not_requested | not_requested | not_requested |

## 运行与交付

实际运行命令包括：

```powershell
python -X utf8 _report/b5/prepare_build.py
& E:/2026.1/Vivado/bin/vivado.bat -mode batch -source D:/vivado_project/H7_KU5P/_report/b5/build_latest.tcl -log D:/vivado_project/H7_KU5P/_report/b5/build.log -journal D:/vivado_project/H7_KU5P/_report/b5/build.jou
python -X utf8 verification/run_window_checks.py --suite regressions --fifo-netlist D:/vbuild/H7_20261124_led/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output D:/vivado_project/H7_KU5P/_report/b4/reg
python -X utf8 _report/b4/check_10km.py
python -X utf8 _report/b5/stage/verification/run_session_checks.py --root D:/vivado_project/H7_KU5P/_report/b5/stage --fifo-netlist D:/vbuild/H7_20261124_led/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output D:/vivado_project/H7_KU5P/_report/b5/sim
& E:/2026.1/Vivado/bin/vivado.bat -mode batch -source D:/vivado_project/H7_KU5P/_report/b5/check_reset_cdc.tcl
python -X utf8 _report/b5/verify_release.py --staged-source
python -X utf8 _report/b5/promote_sources.py
# 差异审阅及本地功能提交后更新 source_commit.txt
python -X utf8 _report/b5/audit_register_ip.py
python -X utf8 _report/b5/audit_jesd_width.py
python -X utf8 _report/b5/package_host.py
python -X utf8 _report/b5/package_release.py
python -X utf8 _report/b5/publish_release.py
```

这些是已运行记录，不是可反复覆盖执行的通用脚本。来源 ZIP、输入哈希、原始日志和失败尝试均保留在 `_report/b5/`；脚本快照见 [recorded_builds](../scripts/recorded_builds/polar_125m_spi4_20261203/README.md)，上板文件见 [发布入口](../releases/polar_125m_spi4_20261203/README.md)。

本次未下载 FPGA、擦写 Flash、执行掉电启动或连接板卡验证。PCIe 枚举、DDR 校准、实际 DMA/写盘吞吐、光学表现和 Flash 启动必须在计划的上板验证中确认。
