# 外部同步窗口采集：本地验证记录

日期：2026-11-21。活动工程：`D:/vivado_project/H7_KU5P/project_1.xpr`。
基线提交：`811f92e`。本次范围为 FPGA 源码及工程接线，不生成 bitstream，不做硬件测试。

## 修改合同

- J8/SYNC_FPGA 作为外部同步输入，顶层 `sync_fpga` 对应 AC13，沿用 Bank84 的 LVCMOS18 约束。实际 J17 电压和 AWG 在49.9Ω负载下的电平仍需接线前核实。
- START 先锁定长度/延迟并完成跨域配置，armed 后每个上升沿采一个窗口。默认5000样点=10µs；长度范围8..251200，8点对齐；延迟单位4ns，默认0。
- STOP 取消等待中的延迟；已经开始采样的窗口完整收尾，再排空FIFO和FDMA。
- DDR首1MiB邮箱保留，剩余容量按实际窗口字节数紧密排槽。更改长度前必须停机且消费完旧帧。状态邮箱协议号改为2，ACK仍为1。
- 修复一个由故障仿真复现的问题：请求尚未发出时发生缺拍，FIFO残留无法排空导致STOP永久等待。现在空闲故障态丢弃残留；已承诺的事务仍按原握手补齐，不发布坏帧。
- 不改变 JESD、ADC算法、DDR型号 MT40A512M16HA-083E、PCIe Gen3×8 和256位数据宽度。可选参数追加在原有参数之后，保留旧模块默认行为及位置参数兼容性。

寄存器、数据格式和主机操作流程见 [采集说明](../uisrc/06_ddr4_capture/README.md)。

## 已执行的功能检查

工具：本机 Vivado/xsim 2026.1，Python 3.13。窗口和环形缓冲测试使用真实 AMD XPM CDC、真实 `fifo_256x512_sim_netlist.v`，不使用行为FIFO替代跨域链。DDR/FDMA对端在窗口测试中使用带反压和延迟应答的行为模型；另有实际 `ui_FDMA` 的AXI读写测试。

| 检查 | 结果及覆盖 |
|---|---|
| 窗口集成 `tb_window_capture`，mode 0 | PASS；7个正常窗口，逐点核对126851个256位拍；默认/最小/最大窗口，延迟0/1/13/最大值取消，长高电平不重复，STOP收尾、额外沿、满环、ACK及地址回卷 |
| mode 1 | PASS；源valid缺拍，不发布坏帧，STOP可完成 |
| mode 2 | PASS；真实FIFO溢出后恢复FDMA反压，排空且不发布坏帧 |
| mode 3 | PASS；FDMA无进展超时后保持已承诺请求，恢复对端后排空，不发布坏帧 |
| mode 4 | PASS；FDMA已经送数时发生缺拍，补齐承诺长度而不发布坏帧 |
| `tb_window_config` | PASS；真实XPM，6组完整2GiB几何、8/5000/251200点、最大延迟，以及低32位游标从0xFFFFFFFF到0后的正确定位；黄金值使用独立64位原生算术 |
| `tb_axi_lite_reg` | PASS；75笔写、73笔读，AW/W任意先后、WSTRB、读写反压及地址错误；新参数范围和busy保护另由窗口集成测试覆盖 |
| `tb_fdma_window_boundary` | PASS；实际FDMA从0x00104E20读写625拍，读写各6个burst，逐拍回读一致；所有AW/AR均不跨4KiB边界 |
| `tb_continuous_ring` | PASS；旧默认模式回归，累计produced=6、consumed=5，ACK、满环、回卷和显式停启保持正确 |
| `verify_axi_lite_reg.py` | PASS；IP-XACT、BD端口/连线、XPR活动源码、AC13输入、DDR几何、MIG型号和XDMA配置 |
| `window_capture_model.py` | PASS；窗口点数/延迟及DDR地址界限的独立数学合同 |
| BD `validate_bd_design` | PASS；更新自定义IP后重新连接并核对6个新增配置/状态端口 |
| 活动D盘工程刷新 | 重新打开真实D盘XPR，确认top不变及6个端口连接；强制生成BD后核对 `system.v`、wrapper与已验证候选的RTL token一致，清除旧端口缓存影响 |
| 完整顶层 RTL 接口展开 | PASS；包含更新后的BD、wrapper、自定义AXI-Lite和FDMA RTL；其余厂商IP以当前XCI确认的接口边界展开，不据此声称厂商IP内部功能或时序已验证 |

全流程原始日志保存在本机 `_report/window_sync_20261121/`。最终源码对应日志：`final_window_check/tb_window_capture/simulate_mode_*.log`、`final_regressions/*/simulate.log`、`reports/candidate_bd_retry.log`。早期故障复现和修复记录仍保留。随附 `window_capture_evidence.json` 保存源码哈希、PASS摘录及原生门禁状态。

## 综合及检查边界

新增配置模块与窗口写入模块分别做了本地综合。写入模块的FIFO在综合检查中保留接口黑盒，功能仿真使用真实网表。综合前时序检查只覆盖已约束的内部路径：ADC/主机时钟4ns、DDR UI时钟3.001ns；不包含布线延迟签核、板级输入输出时序或全工程实现。

- 配置模块综合完成，内部受约束路径预布线WNS为+1.044ns；窗口写入模块为+1.407ns。这里未设置板级I/O延迟，不能推广为全工程时序通过。
- 综合网表定位到恰好一个 `sync_pipe_adc_reg[0]/D`，确认输入异步豁免作用于第一级同步器。实际顶层层次由 `u_ddr4_cap` 包含该寄存器。
- CDC检查复现了 `config_busy` 组合译码直接跨域的CDC-10。已为ready/empty/独立状态位启用UI域输入寄存，重新仿真、综合并报告：最终CDC无Critical，保留1项CDC-6警告，对应明确按独立标志解释的状态数组，不承诺这些位的原子一致性。配置参数和累计消费游标使用完整握手，不使用这种独立位同步。
- 窗口写入模块综合存在预期的FIFO黑盒提示，该检查不覆盖FIFO内部；真实FIFO功能由xsim网表测试覆盖。完整顶层接口展开也不是全设计综合/实现签核。
- 在隔离工程直接展开顶层时，未生成的IP端口桩曾导致缺模块错误；后续使用已核对的当前XCI厂商接口边界、实际自定义IP RTL完成展开。早期用整板约束做子模块综合产生的无匹配对象警告不作为结论，最终使用只含模块自身时钟/CDC约束的独立综合报告。

没有运行 `write_bitstream`、实现布线、PCIe枚举、上位机C2H实测或AWG接线验证。

## 原生技能门禁（与功能验证分别记录）

使用 `readable-verilog-generator` 的严格模式检查7个新增或修改的手写RTL模块，未将未通过的风格门禁写成通过。实际结果：

| 公共门禁 | 结果 |
|---|---|
| compile | 7个模块均passed，formatter-AST无语法解析错误 |
| ast | failed：格式模板一致性检查不通过，区别于语法解析失败 |
| readability | failed：通用命名、区域模板、注释覆盖和组合操作预算等规则尚未全部满足 |
| comment | capture_ring_manager passed，其余failed |
| naming | failed；保留原工程公开接口，未为通用前缀规则改名 |
| profile | 配置/窗口/写入/邮箱/AXI从接口passed；top及AXI包装层failed |
| testbench | 原生门禁not_requested；独立真实xsim结果见上表 |
| toolchain | 原生门禁not_requested；本机Vivado证据单独记录 |

本次遵从项目AGENTS中的既有接口、复位、层次和用户列布局优先级。没有启用曾产生语义改变的自动多目标always拆分。中文注释补充和布局整理核对了去注释RTL token一致性。

原生结果在 `_report/window_sync_20261121/reports/native_gate/`。不能据功能仿真通过宣称严格门禁、全工程时序或上板签核通过。

模块规格和WaveDrom图随源码提供。AXI两个模块的 `write-spec --source` 独立接口提取误将位宽参数当端口；记录原始诊断，使用formatter-AST的完整端口事实核对，再以无source形式渲染合同，未虚构端口绕过诊断。纯接口RTL提取也遇到厂商旧式端口列表限制；顶层展开的厂商接口通过已核对的XCI manifest渲染，并明确作为黑盒边界。未安装新技能或工具，使用用户指定的本机Vivado；未执行远程工具链。

## 重复执行

在工程根目录运行：

```powershell
python verification/run_window_checks.py --vivado E:/2026.1/Vivado
```

如FIFO仿真网表位置不同，追加 `--fifo-netlist <真实fifo_256x512_sim_netlist.v路径>`。`--suite window`只运行窗口正常/故障测试，`--suite regressions`运行配置、AXI、FDMA边界及旧环回归。日志写入被Git忽略的 `_report/window_checks/`。

本机普通xsim启动器出现过访问冲突，因此脚本使用Vivado支持的 `xelab --standalone --mt off` 和生成的 `axsim.bat`。模式通过测试数据文件选择；脚本校验实际运行模式与PASS，防止把重复的正常测试误算为故障覆盖。
