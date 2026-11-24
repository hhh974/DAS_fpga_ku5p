# axi_lite_reg_slave_lite_v1_0_S00_AXI 模块规范

> RTL: `axi_lite_reg_slave_lite_v1_0_S00_AXI.v`

## 1. 模块目的

START/STOP、窗口样点数、触发延迟、数据源模式和只读状态的AXI-Lite从接口

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "S_AXI_ACLK", "edge": "posedge", "additional_domains": ["host_clk", "ui_clk", "clk_adc"]}`
- 复位：`{"name": "S_AXI_ARESETN", "active": "low", "synchronous": true}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `capture_start` | output | 1 | S_AXI_ACLK | control_or_data | 有效 START 写事务产生的单拍命令 |
| `capture_stop` | output | 1 | S_AXI_ACLK | control_or_data | 有效 STOP 写事务产生的单拍命令 |
| `S_AXI_ACLK` | input | 1 | S_AXI_ACLK | clock | AXI-Lite 所属时钟 |
| `S_AXI_ARESETN` | input | 1 | S_AXI_ACLK | control_or_data | AXI-Lite 低有效同步复位 |
| `S_AXI_AWADDR` | input | [C_S_AXI_ADDR_WIDTH-1:0] | S_AXI_ACLK | control_or_data | 写寄存器字节偏移，完整译码避免地址别名 |
| `S_AXI_AWPROT` | input | [2:0] | S_AXI_ACLK | control_or_data | AXI 保护属性，当前寄存器不区分权限 |
| `S_AXI_AWVALID` | input | 1 | S_AXI_ACLK | control_or_data | 写地址有效；与 READY 同周期完成握手 |
| `S_AXI_AWREADY` | output | 1 | S_AXI_ACLK | control_or_data | 写地址可接收；反压期间发送方保持载荷 |
| `S_AXI_WDATA` | input | [C_S_AXI_DATA_WIDTH-1:0] | S_AXI_ACLK | control_or_data | 写入寄存器或命令的32位数据 |
| `S_AXI_WSTRB` | input | [C_S_AXI_DATA_WIDTH/8-1:0] | S_AXI_ACLK | control_or_data | 写数据字节使能，零掩码不改变可写寄存器 |
| `S_AXI_WVALID` | input | 1 | S_AXI_ACLK | control_or_data | 写数据有效；与 READY 同周期完成握手 |
| `S_AXI_WREADY` | output | 1 | S_AXI_ACLK | control_or_data | 写数据可接收；反压期间发送方保持载荷 |
| `S_AXI_BRESP` | output | [1:0] | S_AXI_ACLK | control_or_data | 写响应：合法操作 OKAY，否则 SLVERR |
| `S_AXI_BVALID` | output | 1 | S_AXI_ACLK | control_or_data | 写响应有效；与 READY 同周期完成握手 |
| `S_AXI_BREADY` | input | 1 | S_AXI_ACLK | control_or_data | 写响应可接收；反压期间发送方保持载荷 |
| `S_AXI_ARADDR` | input | [C_S_AXI_ADDR_WIDTH-1:0] | S_AXI_ACLK | control_or_data | 读寄存器字节偏移，完整译码避免地址别名 |
| `S_AXI_ARPROT` | input | [2:0] | S_AXI_ACLK | control_or_data | AXI 保护属性，当前寄存器不区分权限 |
| `S_AXI_ARVALID` | input | 1 | S_AXI_ACLK | control_or_data | 读地址有效；与 READY 同周期完成握手 |
| `S_AXI_ARREADY` | output | 1 | S_AXI_ACLK | control_or_data | 读地址可接收；反压期间发送方保持载荷 |
| `S_AXI_RDATA` | output | [C_S_AXI_DATA_WIDTH-1:0] | S_AXI_ACLK | control_or_data | 寄存器读取快照，反压期间保持 |
| `S_AXI_RRESP` | output | [1:0] | S_AXI_ACLK | control_or_data | 读响应：合法映射 OKAY，否则 SLVERR |
| `S_AXI_RVALID` | output | 1 | S_AXI_ACLK | control_or_data | 读数据有效；与 READY 同周期完成握手 |
| `S_AXI_RREADY` | input | 1 | S_AXI_ACLK | control_or_data | 读数据可接收；反压期间发送方保持载荷 |
| `window_samples` | output | [31:0] | S_AXI_ACLK | control_or_data | 当前窗口样点数，复位5000点 |
| `trigger_delay` | output | [31:0] | S_AXI_ACLK | control_or_data | 当前触发延迟，单位4ns，复位0 |
| `capture_busy` | input | 1 | S_AXI_ACLK | control_or_data | 配置、武装、采样或排空未结束 |
| `capture_ready` | input | 1 | S_AXI_ACLK | control_or_data | DDR 邮箱已就绪 |
| `capture_empty` | input | 1 | S_AXI_ACLK | control_or_data | 已发布帧全部消费且采集链空闲 |
| `capture_status` | input | [31:0] | S_AXI_ACLK | control_or_data | 主机时钟域状态快照，供0x10读取 |
| `capture_raw_adc` | output | 1 | S_AXI_ACLK | configuration | 0选择幅相、1选择原始CHA；供START锁定 |

## 5. 周期行为与延迟

- AW/W任意先后到达分别缓存，收齐后提交一次，写响应未接收期间阻止新写。
- 偏移0/4写bit0产生START/STOP脉冲，读0；8为窗口点数默认5000；12为延迟周期默认0；16只读状态；20（0x14）为DATA_MODE，复位0=幅相，1=原始CHA。
- 按WSTRB合并参数再验证；窗口8..251200且8点对齐，非法写返回SLVERR并保留旧值。
- busy期间拒绝START及参数写；ready=0拒绝START；长度或模式实际变化还要求capture_empty。STOP始终可发。
- 模式写按WSTRB合并后只允许0或1；保留位非零返回SLVERR并保持旧值，零WSTRB为无操作。配置模式读回与STATUS.bit14的已提交模式含义不同。
- AR握手时锁定数据/响应，RREADY反压期间不变；未对齐、未映射以及只读地址写返回SLVERR。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/axi_lite_reg_slave_lite_v1_0_S00_AXI_window-contract.svg)

- WaveJSON：[axi_lite_reg_slave_lite_v1_0_S00_AXI_window-contract.json5](waveforms/axi_lite_reg_slave_lite_v1_0_S00_AXI_window-contract.json5)

## 7. 边界、反压与错误

- STOP/配置/触发交界按文档优先级处理；半帧不作为正常帧发布。
- 环尾、32位累计游标回卷、参数非法和总线反压须有对应验证。

## 8. CDC 与综合约束

- 保留项目复位、数据格式及FDMA握手合同，旧公开接口不因通用命名规则而改名。
- 跨域多位配置使用稳定载荷握手；异步同步脉冲仅第一同步级设输入false-path。
- 本合同不宣称实现时序或上板验证已经通过。

## 9. 验证与验收

- tb_window_capture：真实XPM/FIFO，独立采样点黄金值，窗口、延迟、满环和ACK。
- AXI-Lite协议回归及静态BD/IP-XACT/XPR/XDC核对。
- 原生技能门禁与本地Vivado检查分开记录，不用静态解析代替仿真。

## 10. 可追溯性

- 规格模块：`axi_lite_reg_slave_lite_v1_0_S00_AXI`
- RTL 路径：`axi_lite_reg_slave_lite_v1_0_S00_AXI.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。
