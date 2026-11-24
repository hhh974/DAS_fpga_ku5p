# axi_lite_reg 模块规范

> RTL: `axi_lite_reg.v`

## 1. 模块目的

自定义IP包装：AXI-Lite与窗口控制信号直接映射，不增加流水

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "s00_axi_aclk", "edge": "posedge", "additional_domains": ["host_clk", "ui_clk", "clk_adc"]}`
- 复位：`{"name": "s00_axi_aresetn", "active": "low", "synchronous": true}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `capture_start` | output | 1 | s00_axi_aclk | control_or_data | capture_start，语义及握手见本模块周期行为 |
| `capture_stop` | output | 1 | s00_axi_aclk | control_or_data | capture_stop，语义及握手见本模块周期行为 |
| `s00_axi_aclk` | input | 1 | s00_axi_aclk | clock | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_aresetn` | input | 1 | s00_axi_aclk | reset | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_awaddr` | input | [C_S00_AXI_ADDR_WIDTH-1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_awprot` | input | [2 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_awvalid` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_awready` | output | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_wdata` | input | [C_S00_AXI_DATA_WIDTH-1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_wstrb` | input | [(C_S00_AXI_DATA_WIDTH/8)-1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_wvalid` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_wready` | output | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_bresp` | output | [1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_bvalid` | output | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_bready` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_araddr` | input | [C_S00_AXI_ADDR_WIDTH-1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_arprot` | input | [2 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_arvalid` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_arready` | output | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_rdata` | output | [C_S00_AXI_DATA_WIDTH-1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_rresp` | output | [1 : 0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_rvalid` | output | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `s00_axi_rready` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `window_samples` | output | [31:0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `trigger_delay` | output | [31:0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `capture_busy` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `capture_ready` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `capture_empty` | input | 1 | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `capture_status` | input | [31:0] | s00_axi_aclk | control_or_data | Ports of Axi Slave Bus Interface S00_AXI |
| `capture_raw_adc` | output | 1 | s00_axi_aclk | configuration | DATA_MODE.bit0直通输出，不增加流水 |

## 5. 周期行为与延迟

- 保持原有AXI-Lite信号及START/STOP公开接口，新增长度、延迟输出及busy/ready/empty/status输入。
- 所有端口直接连接从接口，信号均属于s00_axi_aclk时钟域；跨域由capture_window_config负责。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/axi_lite_reg_window-contract.svg)

- WaveJSON：[axi_lite_reg_window-contract.json5](waveforms/axi_lite_reg_window-contract.json5)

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

- 规格模块：`axi_lite_reg`
- RTL 路径：`axi_lite_reg.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。
