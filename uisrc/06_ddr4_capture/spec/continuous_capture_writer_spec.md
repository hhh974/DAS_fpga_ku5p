# continuous_capture_writer 模块规范

> RTL: `continuous_capture_writer.v`

## 1. 模块目的

连续采集、环容量预留、幅相打包及双时钟 FIFO；只在块边界停采或因环满拒绝下一块。

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| FRAME_BEATS | 32768 | 每个数据块的 256 bit 拍数 |
| SLOT_BYTES | 1048576 | 相邻槽起始地址的字节跨度 |
| N_FRAMES | 2047 | 环形数据槽数量 |
| FRAME_BASE | 32'h0010_0000 | 数据槽起始字节地址 |
| STALL_CYCLES | 333250 | 写事务连续无进展超时周期 |

## 3. 时钟与复位

- 时钟：`{"name": "clk_adc", "edge": "posedge", "additional_domain": "ui_clk"}`
- 复位：`{"name": "rstn_adc", "active": "low", "synchronous": true, "ui_reset": "ui_rstn"}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `clk_adc` | input | 1 | clk_adc | clock | ADC 样点与打包时钟 |
| `rstn_adc` | input | 1 | clk_adc | reset | ADC 域低有效同步复位 |
| `enable` | input | 1 | clk_adc | control_or_data | 运行请求电平；正常撤销后采完当前块 |
| `valid` | input | 1 | clk_adc | control_or_data | 本拍两路幅相样点有效 |
| `mag0` | input | 16 | clk_adc | control_or_data | 第一路样点幅度 |
| `ph0` | input | 16 | clk_adc | control_or_data | 第一路样点相位 |
| `mag1` | input | 16 | clk_adc | control_or_data | 第二路样点幅度 |
| `ph1` | input | 16 | clk_adc | control_or_data | 第二路样点相位 |
| `ui_clk` | input | 1 | ui_clk | clock | DDR UI 时钟 |
| `ui_rstn` | input | 1 | ui_clk | reset | UI 域低有效同步复位 |
| `consumed_blocks_ui` | input | 32 | ui_clk | control_or_data | 已验证的主机累计消费游标，可一次前进多个块 |
| `fdma_waddr` | output | 32 | ui_clk | status | 写字节地址，事务期间保持 |
| `fdma_wareq` | output | 1 | ui_clk | status | 写请求，保持至 busy 接单 |
| `fdma_wsize` | output | 16 | ui_clk | status | 写长度，单位为 256 bit 数据拍 |
| `fdma_wbusy` | input | 1 | ui_clk | control_or_data | FDMA 写事务进行中，拉低表示应答收齐 |
| `fdma_wdata` | output | 256 | ui_clk | status | 当前 256 bit 写数据 |
| `fdma_wvalid` | output | 1 | ui_clk | status | 写数据有效，与 ready 同高才传输 |
| `fdma_wready` | input | 1 | ui_clk | control_or_data | FDMA 本拍接受写数据 |
| `st_frame_wr_cnt` | output | 32 | ui_clk | status | UI 域已完成且可发布的累计块数 |
| `st_fifo_overflow` | output | 1 | ui_clk | status | 同步到 UI 域的 FIFO 溢出故障 |
| `st_sample_gap` | output | 1 | ui_clk | status | 同步到 UI 域的源数据缺拍故障 |
| `st_capture_active` | output | 1 | ui_clk | status | UI 域同步后的块采集进行中 |
| `st_write_timeout` | output | 1 | ui_clk | status | 底层写事务超时，锁存到复位 |
| `st_ring_full` | output | 1 | ui_clk | status | 环满已锁存，需显式停启恢复 |
| `st_idle` | output | 1 | ui_clk | status | 源端、FIFO 和写端均空闲，且连续确认四个 UI 周期 |
| `st_writer_state` | output | 2 | ui_clk | status | 底层写入状态，编码保持不变 |

## 5. 周期行为与延迟

- 每个 ADC 时钟周期处理两个幅相样点，单对格式为 {ph1,mag1,ph0,mag0}，四对组成一个 256 bit 数据拍。
- 每个数据拍从低到高依次保存先到的第一对至最后到的第四对。打包寄存与 FIFO 写使能保持原流水关系。
- 块之间连续采样；正常 STOP 在当前固定块结束后停止，FIFO 和 FDMA 继续排空。
- 新块开始前预留环槽，started_blocks-consumed_blocks 小于 N_FRAMES 才能预留。
- 环满仅阻止下一块并锁存；游标前进本身不重启，需显式 STOP 后的新 START 上升沿且已有空槽。
- 消费游标允许跳跃，使用稳定多位载荷握手跨到 ADC 域；发送至确认结束前保持载荷。
- UI 域整链空闲需连续四拍确认，缺拍、溢出、写超时按原约定锁存到复位。

## 6. WaveDrom 时序图

### 连续采集与四对样点打包

展示四对样点合成一个数据拍的概念；打包输出寄存后在后续 FIFO 写沿被接收，实际块边界由 PAIRS_PER_BLOCK 决定。 本图为设计说明，不是仿真、物理 CDC 或上板证据。

![连续采集与四对样点打包](waveforms/continuous_capture_writer_transaction-phases.svg)

- WaveJSON：[continuous_capture_writer_transaction-phases.json5](waveforms/continuous_capture_writer_transaction-phases.json5)

## 7. 边界、反压与错误

- 同步复位和状态异常恢复路径与原代码一致。
- 长期反压或不满足退出条件时按原逻辑保持等待或锁存超时。
- 同拍事件优先级和非阻塞赋值的旧值语义保持。

## 8. CDC 与综合约束

- 保留原公开参数及端口名称、方向、顺序、位宽。
- 保留原时钟域、同步复位、调试编码和协议拍数，不新增流水。
- 自动 always 拆分关闭，声明初始化约定保持不变。

## 9. 验证与验收

- 针对源文件与改写候选进行二值模块时序等价检查。
- 针对默认、工程实际及有关参数边界的配置检查公开接口和子模块参数。
- FIFO/CDC/子写入器输出抽象为共同任意输入，并比较发送给这些接口的全部信号。
- 运行原生严格门禁；将未通过项和独立等价结果分别保留。

## 10. 可追溯性

- 规格模块：`continuous_capture_writer`
- RTL 路径：`continuous_capture_writer.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。

## 11. 维护布局

本次按用户列对齐规范整理端口、声明、过程赋值、连续赋值和命名例化。保留上述接口、同步复位、逐拍行为与时序图语义；状态跳转与状态任务分区清楚，等待和故障路径用中文说明。验证结果独立保存在本次改动报告中。
