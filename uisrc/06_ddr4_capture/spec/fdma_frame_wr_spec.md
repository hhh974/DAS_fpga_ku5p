# fdma_frame_wr 模块规范

> RTL: `fdma_frame_wr.v`

## 1. 模块目的

固定槽跨度的 DDR 环形写入；请求、数据和写应答分阶段握手，正常完成后才发布块。

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| N_FRAMES | 1024 | 环形数据槽数量 |
| FRAME_BASE | 32'h0100_0000 | 数据槽起始字节地址 |
| FRAME_BEATS | 6400 | 每个数据块的 256 bit 拍数 |
| STALL_CYCLES | 333250 | 写事务连续无进展超时周期 |
| RUNTIME_CONFIG | 0 | 是否启用空闲时的动态块长提交 |
| SLOT_BYTES | FRAME_BEATS * 32 | 相邻槽起始地址的字节跨度 |

## 3. 时钟与复位

- 时钟：`{"name": "clk", "edge": "posedge", "additional_domain": "none"}`
- 复位：`{"name": "rstn", "active": "low", "synchronous": true, "ui_reset": "not applicable"}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `clk` | input | 1 | clk | clock | FDMA/UI 域采样时钟 |
| `rstn` | input | 1 | clk | reset | 低有效同步复位，清除事务及锁存故障 |
| `source_fault` | input | 1 | clk | control_or_data | 源缺拍或溢出故障，禁止发布不完整块 |
| `cfg_apply` | input | 1 | clk | control_or_data | 空闲且 FIFO 排空时提交长度配置 |
| `cfg_frame_beats` | input | 16 | clk | control_or_data | 配置块长度，单位为 256 bit 拍 |
| `fifo_dout` | input | 256 | clk | control_or_data | FWFT FIFO 当前队首的 256 bit 数据 |
| `fifo_empty` | input | 1 | clk | control_or_data | FIFO 为空或尚未退出复位 |
| `fifo_rd_en` | output | 1 | clk | status | FDMA 真正接收实际 FIFO 数据时弹出一拍 |
| `frame_wr_cnt` | output | 32 | clk | status | 已完成且可发布的累计正常数据块数 |
| `write_timeout` | output | 1 | clk | status | 写事务无进展超时，锁存到复位 |
| `state_debug` | output | 2 | clk | status | 保留原 ILA 编码的写状态 |
| `fdma_waddr` | output | 32 | clk | status | 写字节地址，事务期间保持 |
| `fdma_wareq` | output | 1 | clk | status | 写请求，保持至 busy 接单 |
| `fdma_wsize` | output | 16 | clk | status | 写长度，单位为 256 bit 数据拍 |
| `fdma_wbusy` | input | 1 | clk | control_or_data | FDMA 写事务进行中，拉低表示应答收齐 |
| `fdma_wdata` | output | 256 | clk | status | 当前 256 bit 写数据 |
| `fdma_wvalid` | output | 1 | clk | status | 写数据有效，与 ready 同高才传输 |
| `fdma_wready` | input | 1 | clk | control_or_data | FDMA 本拍接受写数据 |

## 5. 周期行为与延迟

- WAIT_FRAME / WAIT_ACCEPT / WRITE_DATA / WAIT_RESPONSE 保留 ILA 编码 0/1/2/3。
- 运行时长度只在空闲、FIFO 空且 FDMA 不忙并满足长度范围时提交，配置提交优先于新事务。
- 只在 valid-ready 接受实际 FIFO 数据时弹出队首；最后一拍接受后等待写应答。
- 源故障或超时会阻止发布；剩余实际数据用完后补零收尾，补零选择保持到事务结束。
- wbusy 拉低且无故障、无补零才增加完成计数并推进或回绕槽地址。

## 6. WaveDrom 时序图

### 块写入三阶段握手

省略中间数据拍和可变反压等待；计数发布发生在 busy 拉低的完成采样沿。 本图为设计说明，不是仿真、物理 CDC 或上板证据。

![块写入三阶段握手](waveforms/fdma_frame_wr_transaction-phases.svg)

- WaveJSON：[fdma_frame_wr_transaction-phases.json5](waveforms/fdma_frame_wr_transaction-phases.json5)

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

- 规格模块：`fdma_frame_wr`
- RTL 路径：`fdma_frame_wr.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。

## 11. 维护布局

本次按用户列对齐规范整理端口、声明、过程赋值、连续赋值和命名例化。保留上述接口、同步复位、逐拍行为与时序图语义；状态跳转与状态任务分区清楚，等待和故障路径用中文说明。验证结果独立保存在本次改动报告中。
