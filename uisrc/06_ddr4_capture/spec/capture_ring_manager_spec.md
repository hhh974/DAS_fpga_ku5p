# capture_ring_manager 模块规范

> RTL: `capture_ring_manager.v`

## 1. 模块目的

DDR[0x00] 为消费 ACK，DDR[0x20] 为采集状态；两类邮箱都占一个对齐的 256 bit 数据拍。

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| BLOCK_BYTES | 1048576 | 状态包发布的数据块字节数 |
| BLOCK_COUNT | 2047 | 数据区环槽数量 |
| POLL_CYCLES | 30000 | ready 且读状态空闲时的轮询间隔 |
| TIMEOUT_CYCLES | 300000 | 邮箱事务连续无进展超时周期 |

## 3. 时钟与复位

- 时钟：`{"name": "clk", "edge": "posedge", "additional_domain": "none"}`
- 复位：`{"name": "rstn", "active": "low", "synchronous": true, "ui_reset": "not applicable"}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `clk` | input | 1 | clk | clock | FDMA/UI 域采样时钟 |
| `rstn` | input | 1 | clk | reset | 低有效同步复位，清除事务及锁存故障 |
| `produced_blocks` | input | 32 | clk | control_or_data | DDR 已提交的累计正常块数 |
| `capture_active` | input | 1 | clk | control_or_data | 采集端正在处理数据块 |
| `capture_idle` | input | 1 | clk | control_or_data | 整条采集写入链已经排空 |
| `capture_faults` | input | 4 | clk | control_or_data | 采集故障位，原状态布局保持 |
| `command_sequence` | input | 16 | clk | control_or_data | 主机启停命令累计序号，原样写入状态高位 |
| `consumed_blocks` | output | 32 | clk | status | 合法 ACK 确认的累计消费游标 |
| `ready` | output | 1 | clk | status | 初始化完成且不存在邮箱协议或超时故障 |
| `ack_error` | output | 1 | clk | status | ACK 魔数、版本或游标范围错误，锁存到复位 |
| `read_timeout` | output | 1 | clk | status | ACK 读取无进展超时，锁存到复位 |
| `write_timeout` | output | 1 | clk | status | 写事务无进展超时，锁存到复位 |
| `meta_waddr` | output | 32 | clk | status | 元数据通道：写字节地址，事务期间保持 |
| `meta_wareq` | output | 1 | clk | status | 元数据通道：写请求，保持至 busy 接单 |
| `meta_wdata` | output | 256 | clk | status | 元数据通道：当前 256 bit 写数据 |
| `meta_wvalid` | output | 1 | clk | status | 元数据通道：写数据有效，与 ready 同高才传输 |
| `meta_wbusy` | input | 1 | clk | control_or_data | 元数据通道：FDMA 写事务进行中，拉低表示应答收齐 |
| `meta_wready` | input | 1 | clk | control_or_data | 元数据通道：FDMA 本拍接受写数据 |
| `fdma_raddr` | output | 32 | clk | status | ACK 邮箱读取字节地址 |
| `fdma_rareq` | output | 1 | clk | status | ACK 邮箱读请求 |
| `fdma_rsize` | output | 16 | clk | status | 读取拍数，本管理器固定为一拍 |
| `fdma_rready` | output | 1 | clk | status | 本模块正在等待接收读数据 |
| `fdma_rbusy` | input | 1 | clk | control_or_data | FDMA 读事务进行中 |
| `fdma_rdata` | input | 256 | clk | control_or_data | 当前 256 bit ACK 数据 |
| `fdma_rvalid` | input | 1 | clk | control_or_data | 当前读数据有效 |

## 5. 周期行为与延迟

- DDR 字节地址 0x00 保存主机消费 ACK，0x20 保存采集状态，每包一拍 256 bit，数据区从 0x00100000 开始。
- 复位先写初始化 ACK，busy 结束后置初始化完成；状态变化先锁定快照，再请求写入。
- 只有元数据写应答完成后更新已发布快照，事务中不跟随外部状态修改数据。
- ready 后每 POLL_CYCLES 空闲周期轮询一次 ACK，读取一拍后等待读事务结束。
- ACK 魔数为 0x314b4341、版本为 1；模 2^32 的消费增量不得超过已完成未消费块数。允许一个 ACK 释放多个块。
- 状态包从低到高为魔数 0x31504143、版本、数据基址、块字节数、块数量、生产游标、消费游标、标志。
- 超时和 ACK 错误锁存并撤销 ready，但在途请求和握手保持，不强行取消。

## 6. WaveDrom 时序图

### 邮箱写入与 ACK 发布阶段

读写状态机可以并行运行；图只表示关键事务阶段，不主张固定反压延迟。 本图为设计说明，不是仿真、物理 CDC 或上板证据。

![邮箱写入与 ACK 发布阶段](waveforms/capture_ring_manager_transaction-phases.svg)

- WaveJSON：[capture_ring_manager_transaction-phases.json5](waveforms/capture_ring_manager_transaction-phases.json5)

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

- 规格模块：`capture_ring_manager`
- RTL 路径：`capture_ring_manager.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。

## 11. 维护布局

本次按用户列对齐规范整理端口、声明、过程赋值、连续赋值和命名例化。保留上述接口、同步复位、逐拍行为与时序图语义；状态跳转与状态任务分区清楚，等待和故障路径用中文说明。验证结果独立保存在本次改动报告中。
