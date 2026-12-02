# capture_session_control 模块规格

本模块管理会话和累计位置，不处理采样值。详细寄存器见 [会话协议](../../../docs/SESSION_PROTOCOL_20261202.md)。

## 接口与时钟

host_clk/host_rstn 为 PCIe AXI-Lite 时钟及同步复位。request 为提交脉冲，request_payload[231:200] 请求序号、[199:192] 操作、[191:128] ACK64、[127:0] 会话ID。busy 覆盖完整往返；response[639:0] 在完整响应到达前保持冻结。

ui_clk/ui_rstn 为 DDR UI 时钟及同步复位，adc_clk 为 ADC 处理时钟。stopped、capture_idle、cursor_idle、mailbox_idle、ring_ready、produced[63:0]、flags[31:0]、samples[31:0]、delay_cycles[31:0]、stride[31:0]、slots[31:0] 均为 UI 域输入。consumed[63:0] 为 UI 域权威消费计数。valid_host 为同步到主机的有效位；pause_ui 停止新增管理事务，clear_ui/clear_host/clear_adc 分别属于对应时钟域。

## 状态机

主机状态 IDLE、SEND、RELEASE、REPLY 管理请求完整握手和响应回传。reply_seen 保留提前到达的响应；UI空闲标志寄存后同步，避免上一轮握手尚未撤销就提交新命令。

UI状态 IDLE接收、CHECK检查、QUIET等待排空、CLEAR等待两域清理确认、RELEASE等待确认撤销、READY等待重新就绪、SNAPSHOT同拍锁存、SEND/ACK完成响应握手。快照和ACK经CHECK直接进入SNAPSHOT，INIT必须走完整清理路径。

ACK需会话有效、ID相等且C≤ACK≤P。INIT需STOP已完成、采集链空闲、P=C、无硬故障、新ID非零且不同于旧ID。TIMEOUT_CYCLES为等待阶段UI周期预算；清理前超时保留旧会话，清理后超时保留无效状态。清理确认缺失时持续clear，禁止START。

UI复位清除ID、C和有效位，主机复位被UI观察后使会话无效。新ID只在清理撤销和FIFO/邮箱重新就绪后提交。

## 时序

```text
request    ___|一拍|____________________________________
UI执行     接收 检查 等空闲 清理 等确认 重新就绪 锁存快照
clear_ui   ________________|高保持|_____________________
valid      旧有效___________|低|_____________|新有效|____
response   上次冻结值_______________________本次冻结值
busy       ___|保持至完整握手和响应完成|________________
```

## 验证

tb_capture_session覆盖64位快照冻结、会话校验、非法ACK、INIT拒绝、排空超时和ADC缺时钟。tb_session_window使用真实XPM和FIFO网表，检查AXI-Lite请求、幅相和原始帧、DDR应答后发布、跨域计数清理及首槽地址。

## 输出速率快照

响应word1为接口2，word19/0xCC为输出采样率：flags.bit14为0时125000000，为1时500000000。采样率与word17模式、word12源点数、stride及计数在同一个UI沿冻结，跨域宽度仍640位。INIT/ACK64条件、握手和时序不变。

```text
U_SNAPSHOT沿：同时锁存模式/采样率/N/stride/P64/C64
U_SEND/ACK：保持640位载荷 → 主机整体接收 → 响应保持至下次命令
```
