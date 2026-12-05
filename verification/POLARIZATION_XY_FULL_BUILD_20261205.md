# 双偏振 RAW 整片构建记录

任务日期：2026-12-05。源码父提交为 `56dbe43be4349a12ba944325fc689f2446eddf65`，
分支 `codex/polarization-diversity-raw-xy`，构建目录 `D:/vivado_project/H7_KU5P_XY`。
工具为 Vivado/xsim 2026.1，器件 `xcku5p-ffvb676-2-i`。本次构建不复用历史整片
布局布线 checkpoint；原目录 `D:/vivado_project/H7_KU5P` 没有被替换。

## 发现并修复的 CDC 问题

`window_capture_writer` 原来先将 UI 域 `st_write_timeout` 和 `st_write_error`
进行组合 OR，再进入 ADC 域两级同步器。使用实际 FIFO 综合 checkpoint 的独立
`report_cdc` 检出 1 项 CDC-10 Critical。现在两路故障分别经过两级 `ASYNC_REG`
同步器，仅在 ADC 域合并。保持现有同步复位、接口、流水时序和 `u_fifo/u_writer` 层次。
相同时钟条件下重新综合并检查：CDC-3 Info 为 20，Critical 为 0。

新增 RAW 测试模式 6：默认 N=5000，在第 140 拍以后注入一拍写错误，输入继续保持
有效。检查 ADC 停止接纳数据、只发起一个 625 拍事务、余拍补零、STOP 排空、
P 保持为 0，且没有误报缺拍、FIFO 溢出或写超时。

修复后独立 xsim 回归全部通过：RAW 7 组、旧窗口 10 组、会话与复位 3 组，共 20 组。
之前的 29 组验证保留在[源码阶段记录](POLARIZATION_XY_VALIDATION.md)，不计为本轮重新执行。
最终工程配置下重新执行 `verify_axi_lite_reg.py` 和 `verify_session_contract.py` 均通过；
检查包括 IP-XACT、BD、V3 快照宽度、模式字段、FDMA 错误网络、FIFO 计数和 ILA 连线。

本轮回归使用厂商综合的真实 FIFO 功能网表。缓存 checkpoint 的全部 168 个
组件参数与 XPR 实际引用的 `fifo_256x512_1/fifo_256x512.xci` 一致，包括两侧计数端口。
导出时对所有内部模块增加前缀，并恢复顶层名称 `fifo_256x512`，避免与参数化 XPM 库重名。
没有使用自制 FIFO 行为模型代替。此前缺少 DCP、缓存顶层名不匹配、内部 XPM 重名的
失败尝试单独保留，不作为通过证据。

## 可重跑入口

在本工程根目录运行，报告路径可改为新的独立目录：

```powershell
E:/2026.1/Vivado/bin/vivado.bat -mode batch -log _report/xy_full.log -journal _report/xy_full.jou -source scripts/build_polarization_bitstream.tcl -tclargs all _report/polarization_xy_full/rebuild
```

脚本还支持 `synth`、`impl`、`export` 三个续跑阶段。本次实际分阶段执行，日志保存在
`_report/polarization_xy_full/attempt_1/`。每次修复后使用新日志，保留旧失败记录。
同时只运行一个 IP 综合任务，工具线程上限为 2，以适应本机 16 GB 内存。

完整网表链接后检查残余黑盒、ADC/UI/SPI 时钟及故障同步器。布线后检查 setup、hold、
pulse width、总线 skew、时钟布线、DRC、CDC 和内部时序覆盖。只有通过这些检查才从
同一个已布线设计写出 BIT 与 LTX。外部 SYSREF/SYNC 时序不靠虚构延迟或新增 false path 豁免。

`verification/verify_polarization_build.py` 独立回读原始报告、源码快照、BIT 头及长度、
LTX 核 UUID/新增探针和 SPIx4 配置，并生成 SHA-256 清单。报告源快照在 CDC 修复与
20 组回归之后、整片顶层综合之前冻结；构建过程中 Vivado 更新的 XPR 运行状态另行保留。

重建本次发布的相同源码后，可使用发布目录中的输入清单进行独立回读：

```powershell
Copy-Item -LiteralPath releases/raw_xy_20261205/source_manifest.json -Destination _report/polarization_xy_full/rebuild/source_after_cdc_fix.json
python -X utf8 verification/verify_polarization_build.py _report/polarization_xy_full/rebuild
```

若修改 RTL、IP 或约束，应在新构建开始前另存一份输入清单；本版清单保留用于追溯。
提交前还要从 Git 暂存区回读源码和发布
文件，确认文本换行规范化后源码一致，BIT/LTX 和报告 ZIP 的原始字节一致。

## 原生技能门禁和独立验证的边界

对修改后的 RTL 和 testbench 再次运行 `readable-verilog-generator` 严格原生门禁。
`window_capture_writer` 为 1349 项错误、17 项 strict warning；compile/profile 通过，
ast/readability/comment/naming 未通过，testbench/toolchain 为 not_requested。
`tb_raw_xy_capture` 为 77 项注释位置错误，其余被请求的原生项通过。
不把独立 xsim/Vivado 的结果改写为原生八项全通过；未执行自动 always 拆分。
WaveDrom 渲染器及技能依赖仍未安装，规格 SVG 未完成。

## 完整构建结果

整片综合、实现和布线后已约束路径的时序检查通过。最终实现进程退出码为 0，
没有 Error 或 Critical Warning；重新打开本次 `top_routed.dcp` 的复核结果一致。

| 检查 | 最终结果 |
| --- | --- |
| setup | WNS +0.208 ns，TNS 0，443,320 个端点中违例 0 |
| hold | WHS +0.010 ns，THS 0，441,608 个端点中违例 0 |
| pulse width | WPWS 0.000 ns，TPWS 0，150,067 个端点中违例 0 |
| 内部时序覆盖 | 无时钟、未约束内部端点、多时钟及组合环等检查均为 0 |
| bus skew | 报告中的 26 条路径全部满足约束，最小裕量 +2.383 ns |
| 布线与黑盒 | 198,728 条需布线网络全部完成，布线错误和残余黑盒均为 0 |
| 全局时钟网络 | 30 条网络均为 ROUTED 或 NOLOADS |
| CDC / DRC | CDC Critical 0；DRC Error / Critical Warning 0 |

布线后使用 LUT 77,047（35.51%）、FF 114,739（26.44%）、BRAM 216.5（45.10%）、
DSP 683（37.45%）。原始层次资源报告随验证包保存。

19 个 IP 和完整顶层综合已通过，最终日志均无错误、无严重告警。普通综合告警保留在
原始报告中。本次新生成的 JESD PHY/接收核网表已逐 lane 检查：PHY 高 32 位为常零，
接收核只消费低 32 位，因此既有 32/64 位通用端口告警没有截掉有效数据。

链接网表确认 ADC/FIFO 写侧周期为 4.000 ns，DDR UI/FIFO 读侧为 3.333 ns，
新增和原有故障同步器的四个寄存器均保留 `ASYNC_REG`。链接后 CDC 为 0 Critical、
288 项 CDC-3 Info、20 项 CDC-9 Info。两项 CDC-6 Warning 分别是带最大延迟/偏斜约束的
频率计 Gray 码和逐位独立的配置状态标志；后者不是管理快照的一致性传输接口。
2037 项 CDC-15 Warning 全部位于厂商 JESD、SmartConnect、XDMA 内部，分别为 1140、
753、144 项，路径分组与原始报告一并保存。

布线后最终 CDC 为 342 项 CDC-3 Info、21 项 CDC-9 Info、6 项 CDC-6 Warning、
1062 项 CDC-15 Warning、0 Critical。CDC-6 中四项来自两个 ILA 内部配置跨域，
其余两项仍是频率计 Gray 码和独立状态标志。CDC-15 均位于厂商 JESD、SmartConnect、
XDMA、ILA 和调试 Hub 中。Gray 总线偏斜已纳入最终 bus-skew 检查。

最终 DRC 保留 33 项 Warning 和 8 项 Advisory，规则及数量与历史完整构建一致。
未降低告警等级，也未通过新例外隐藏违例；基线、原生实现和重新载入后的报告均随包保留。

methodology 原生报告和重载报告都保留 19 项 PCIe watchdog 的 TIMING-16 Warning。
对全部 19 个 R 端点分别检查 setup/hold，各取得 76 条路径：最小裕量分别为
+0.881 / +0.823 ns。完整时钟路径报告明确显示现有厂商 `Setup -start 2` 多周期约束，
有效 requirement 为 4.000 ns；该约束及配套 `Hold -start 1` 来自 PCIe IP 生成的
`ip_pcie4_uscale_plus_impl_x0y0.xdc`，本轮没有为这些端点新增时序例外。
逐端点对照发现 methodology 数值比有效 setup 裕量恰好少 2.000 ns，即一个源时钟周期。
这里报告可复核的数值与约束差异，不推定工具内部实现原因；原始告警没有被删除。
`methodology_warning_review.json` 保存逐端点对照、厂商约束行号/哈希和两组路径报告。

第一次实现的 `link_design` 通过，但自检脚本未将工具自动生成的 `dbg_hub` 列为允许的
调试占位黑盒，在 `opt_design` 前主动退出。这是构建检查脚本的问题。
[AMD UG908 2026.1](https://docs.amd.com/r/2026.1-English/ug908-vivado-programming-debugging/Debug-Hub)
说明调试 Hub 在 `opt_design` 阶段插入。检查已改为仅放行预期名称且能够被
`get_debug_cores` 识别的调试核，并保持布线后黑盒必须为零。失败运行目录、首次日志和
实际执行的脚本快照均保留。`retry1` 发现 hook 变化后运行状态只显示过期，
未被原先的失败状态判断覆盖；构建脚本已增加过期标志和失败标记检查，并在 reset 前
归档运行日志。`retry2` 在读取 IP checkpoint 时异常退出，没有留下具体设计错误；
系统应用日志没有对应崩溃记录，不能确定退出原因。现场另行保存，`retry3` 使用隐藏的
独立后台进程续跑，并额外记录退出码，避免构建进程依赖交互执行会话。

第一次文件导出已经完成全部物理报告及检查，但在遍历调试核属性时遇到 Vivado
12-4097：其中的配置属性只允许在综合视图读取，因而尚未写 BIT 就退出。
导出脚本改为只读取核配对校验所需的 `NAME/UUID`。独立 Python `--physical-only`
检查通过后，将本次 routed DCP、物理报告及实际续跑脚本逐文件冻结 SHA-256，
从同一 DCP 仅续跑调试元数据、LTX 和 BIT 导出。启动前再次核对冻结哈希、
完整物理报告、87 个硬件输入，并在载入后复查器件、完整布线、黑盒及 ILA 核。
没有因元数据读取失败重做或放宽已通过的时序约束；首次失败日志与续跑证据均保留。

续跑成功写出了配套 BIT/LTX，并报告 `Bitgen Completed Successfully`，但
`write_bitstream` 随后没有返回。BIT 写入完成 762 秒后，文件哈希仍不变，
独占读取成功；Vivado 私有内存约 21.2 GB，日志无新增错误。保存进程身份、
日志和文件证据后，仅结束本次构建进程，退出码为 -1。没有伪造原生成功标记。
该异常的内部原因未确定，不能将此工具进程描述为正常退出。

另一个独立 Vivado 进程执行 `write_cfgmem -format BIN -size 32 -interface SPIx4`，
成功读取本次 BIT 并转换，退出码 0，0 Warning / Critical Warning / Error。
随后独立校验器验证 12,436,520 字节配置负载与 BIT 去头内容逐字节一致，同时检查
器件、BIT 长度、全部调试核 UUID、X/Y 原始观察探针和新增高水位/写错误探针。
恢复模式还逐文件复核冻结的物理证据及 DCP 哈希；全部通过后生成独立的
`ARTIFACT_RECOVERY.json`，不生成 `BUILD_COMPLETE.ok`。完整证据保留原退出异常。

本轮文件恢复验证命令如下；它要求本轮的冻结 DCP、报告、退出记录和独立厂商
转换结果全部存在且匹配，不能用来跳过其他失败的构建：

```powershell
python -X utf8 verification/verify_polarization_build.py --recover-completed-bitgen _report/polarization_xy_full/attempt_1
```

最终交付为[配套 BIT/LTX、SHA-256 和原始报告](../releases/raw_xy_20261205/README.md)。
BIT 头实际时间为 `2026/12/06 05:08:42`；BIT 为 12,436,735 字节，LTX 为 115,052 字节。
完整字段和校验值见[构建证据 JSON](POLARIZATION_XY_FULL_BUILD_EVIDENCE.json)。

## 硬件验收范围

`check_timing` 中沿用的外部覆盖项为：输入 `jesd_sysref_p`、`pcie_perst_n`、
`sync_fpga`；输出 `AD9694_SYNC1_P`、`AD9694_SYNC2_P`、`ddr4_rtl_0_reset_n`、
`LMK04828_SPI_RESET`、`led_pcie_link`、`led_pcie_reset_released`、
`AD9694_SPI_SCLK`、`LMK04828_SPI_CLK`。独立校验器按完整端口集合核对，
不允许新增缺口。异步复位/触发/状态输出和 SPI 时钟端口的处理方式见现有 XDC；
SYSREF 与 ADC SYNC 的板外到达时间尚无实测预算。SPI 数据/片选已按输出生成时钟
约束，其板上走线偏差预算也尚未实测。

没有进行 FPGA 下载、Flash 写入或上板测试。FIFO 高水位、2 GB/s 输入下的实际服务能力、
短窗帧率、PCIe 争用和连续运行仍需实测。X/Y 相位、时延以及 JESD 重建重复性也未验收。
旧 Qt 客户端只支持 V2；这版固件需要支持 V3、模式 2 和 XY 交织格式的主机，未附新版 Qt 可执行文件。
