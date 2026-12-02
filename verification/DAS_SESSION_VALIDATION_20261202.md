# DAS 完整计数与会话初始化验证记录

日期：2026-12-02。活动 FPGA 工程为 D:/vivado_project/H7_KU5P/project_1.xpr，修改前 HEAD 为 c0b5685。配套 Qt 目录为 D:/vivado_project/H7_CaptureControl。

## 实现范围

- 新增 capture_session_control：UI 域一致锁存完整 P64/C64、128 位会话 ID、有效位和布局，经完整握手返回冻结响应。
- 新增独立 INIT 和带会话 ID 的 ACK64；START/STOP 保持累计，不自动清零。
- INIT 要求 STOP、采集链排空、P64=C64、无硬故障；等待消费位置 CDC 和邮箱事务结束，再同步清理 host/UI/ADC 的采集管理状态。等待清理撤销、FIFO和邮箱重新就绪后提交新 ID。超时报告失败，清理后失败不恢复有效状态。
- 不复位 XDMA、GT、PERST、MIG、JESD、算法或 FDMA 仲裁器；DDR 数据区不擦零。
- 活动状态协议升级为幅相4、原始CHA5，关闭旧 DDR ACK 轮询。AXI-Lite 扩展见 docs/SESSION_PROTOCOL_20261202.md。
- Qt 从完整快照恢复位置，记录会话 ID；无效且空闲的会话自动初始化，勾选初始化选项可在开始前显式归零。新协议不使用 previousCursor 猜测高位，旧固件被拒绝。
- 更新 IP-XACT、BD 4 个外部端口、wrapper 和 XPR 源引用；重置旧寄存器 OOC run 防止沿用旧接口。仓库 host/H7_CaptureControl 保存实际 Qt 的同版源码及构建入口。

## 本轮功能和工具验证

| 验证 | 结果与边界 |
| --- | --- |
| tb_capture_session | 真实 XPM 仿真通过：64位快照冻结、会话不符/超前/回退ACK、未停止或未消费INIT拒绝、邮箱排空超时、主机域复位失效、ADC停钟超时。产生计数输入由对端模型提供。 |
| tb_session_window | 真实 XPM、真实 FIFO 网表、修改后寄存器/配置/窗口写入/邮箱/仲裁链集成仿真通过；FDMA/DDR对端为行为模型。验证幅相与原始、整帧应答后发布、未读保护、清理ADC预留/消费副本及完整P/C、首槽重用、旧会话ACK拒绝、普通START保持累计。 |
| 原窗口采集 | tb_window_capture 的模式0～8全部通过，覆盖两种格式正常切换及缺拍/溢出/超时等故障。 |
| 其他 RTL 回归 | DDR DCI启动、时钟频率CDC、SPI输出、窗口配置、AXI-Lite、FDMA 4KiB边界、历史环形缓冲均通过。寄存器测试更新新增端口和只读地址预期后为83写/77读。 |
| Qt 模拟回归 | 50项通过、0失败。覆盖新进程跨32位恢复、显式INIT、未读数据拒绝、会话变化禁止ACK，以及模式、环尾、短读、启停、写盘缓冲所有权与文件保护。FakeTransport模拟DMA，真实临时文件写盘；没有访问板卡。 |
| Qt Release | build.ps1 完成，程序在 D:/vivado_project/H7_CaptureControl/build-msvc64/release/capture_control.exe。 |
| BD | IP revision 7→8，4个端口升级、validate_bd_design、输出产品和wrapper生成通过。 |
| 顶层 RTL 展开 | 实际 top、BD、wrapper、自定义IP展开通过；厂商IP使用已有接口黑盒。旧JESD黑盒中32/64位端口宽度及未用输出等告警保留，不能替代完整IP综合网表验证。 |
| 会话模块 OOC 综合 | 0 Error、0 Critical Warning，局部综合完成；部分XPM未用控制端口/时钟源属性告警保留。未完成顶层实现和时序收敛。 |
| 会话 CDC | 最终网表报告CDC-3共11项Info，无Critical；此前host_rstn输入源未寄存产生的CDC-26已通过源寄存修正。显式模块端口时钟域的补充报告见本机证据。不是整工程布线后CDC结论。 |
| 静态检查 | verify_session_contract.py：4个IP/BD端口位宽和连线、XPR引用、15个Qt源码/构建文件副本一致性通过；verify_axi_lite_reg.py、window_capture_model.py通过。 |

原 run_window_checks.py 在寄存器阶段因新增端口的旧 `.*` 测试连接失败；更新测试后单独重跑该阶段通过，再继续FDMA与历史环回归。已通过的窗口模式没有无理由重复运行。最终本机清单逐一验证了18份功能仿真PASS日志。

## 原生技能门禁

应用 readable-verilog-generator。修改前 capture_ring_manager 的只读原生检查：compile passed，ast/readability/comment/naming/profile failed；testbench/toolchain not_requested。

最终 capture_session_control 的原生门禁：compile passed；ast/readability/comment/naming/profile failed，794 errors、13 strict warnings；testbench/toolchain not_requested。原生严格模板、注释/命名、组合复杂度和规格投影等门禁未满足，不宣称技能全部通过。项目要求保留的同步复位、CDC握手及数据通路时序没有为满足通用模板而自动重构。独立 xsim 和 Vivado 证据按上表单独报告，不能用其替代原生门禁结果。

## 证据与未执行范围

本机证据：_report/session_20261202/，含前置跟踪文件备份 prechange.zip、原始哈希、BD/综合脚本与日志、原生报告、软件构建及回归日志、validation_manifest.json。短路径仿真结果保留 D:/vbuild/H7_session20261202/final_sim/ 与 regression/。

未执行完整综合/布局布线/整机时序收敛、生成新BIT/LTX/BIN、下载FPGA、PCIe枚举、真实DMA或Flash验证。旧BIT不包含本次功能，新软件必须与之后生成的新固件配套。

原有 project_1.xpr 未提交的文件排列/报告变化保留；本次提交仅暂存新增模块的必要XPR引用，其他原有和运行元数据差异留在工作区。原Word锁文件和nlviewcommon.logfile不纳入提交。旧发布文件未被替换。
