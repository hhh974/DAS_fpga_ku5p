# top 模块规范

> RTL: `top.v`

## 1. 模块目的

ADC/JESD/幅相算法、外部同步窗口、DDR和XDMA整合顶层

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "glblclk", "edge": "posedge", "additional_domains": ["host_clk", "ui_clk", "clk_adc"]}`
- 复位：`{"name": "cap_rst_sync[2]", "active": "low", "synchronous": true}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `sys_clk_p` | input | 1 | glblclk | control_or_data | 来自板卡时钟，（差分100mhz） |
| `sys_clk_n` | input | 1 | glblclk | control_or_data | sys_clk_n，语义及握手见本模块周期行为 |
| `jesd_clk_p` | input | 1 | glblclk | control_or_data | glbclk 用于core_clk,来自lmk 250mhz |
| `jesd_clk_n` | input | 1 | glblclk | control_or_data | jesd_clk_n，语义及握手见本模块周期行为 |
| `jesd_sysref_p` | input | 1 | glblclk | control_or_data | 子类1同步 脉冲模式 来自lmk 7.8125mhz |
| `jesd_sysref_n` | input | 1 | glblclk | control_or_data | jesd_sysref_n，语义及握手见本模块周期行为 |
| `GTH_REFCLK_P` | input | 1 | glblclk | control_or_data | refclk 用于物理层的GT 来自lmk 250mhz |
| `GTH_REFCLK_N` | input | 1 | glblclk | control_or_data | GTH_REFCLK_N，语义及握手见本模块周期行为 |
| `GTH_RXP` | input | [   3: 0] | glblclk | control_or_data | 4lane  serdes速率10ghz |
| `GTH_RXN` | input | [   3: 0] | glblclk | control_or_data | GTH_RXN，语义及握手见本模块周期行为 |
| `LMK04828_SPI_CS` | output | 1 | glblclk | control_or_data | lmk配置 |
| `LMK04828_SPI_RESET` | output | 1 | glblclk | control_or_data | LMK04828_SPI_RESET，语义及握手见本模块周期行为 |
| `LMK04828_SPI_CLK` | output | 1 | glblclk | control_or_data | LMK04828_SPI_CLK，语义及握手见本模块周期行为 |
| `LMK04828_SPI_SDIO` | output | 1 | glblclk | control_or_data | LMK04828_SPI_SDIO，语义及握手见本模块周期行为 |
| `LMK04828_SYNC` | output | 1 | glblclk | control_or_data | LMK04828_SYNC，语义及握手见本模块周期行为 |
| `LMK04828_LD1` | input | 1 | glblclk | control_or_data | lmk pll 锁定指示 |
| `LMK04828_LD2` | input | 1 | glblclk | control_or_data | lmk pll 锁定指示 |
| `AD9694_SYNC1_P` | output | 1 | glblclk | control_or_data | yxw9694两个链路的sync |
| `AD9694_SYNC2_P` | output | 1 | glblclk | control_or_data | output                              AD9694_SYNC1_N             , |
| `AD9694_SPI_SCLK` | output | 1 | glblclk | control_or_data | yxw9694配置 |
| `AD9694_SPI_CS` | output | 1 | glblclk | control_or_data | output                              AD9694_SYNC2_N             , |
| `AD9694_SPI_SDIO` | output | 1 | glblclk | control_or_data | output                              AD9694_SYNC2_N             , |
| `AD9694_SPI_PDWN` | output | 1 | glblclk | control_or_data | output                              AD9694_SYNC2_N             , |
| `sync_fpga` | input | 1 | glblclk | control_or_data | J8外部同步脉冲输入，AC13/Bank84 |
| `pcie_rxp` | input | [7:0] | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `pcie_rxn` | input | [7:0] | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `pcie_txp` | output | [7:0] | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `pcie_txn` | output | [7:0] | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `pcie_refclk_p` | input | 1 | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `pcie_refclk_n` | input | 1 | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `pcie_perst_n` | input | 1 | glblclk | control_or_data | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| `ddr4_rtl_0_adr` | output | [16:0] | glblclk | control_or_data | ddr4_rtl_0_adr，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_ba` | output | [1:0] | glblclk | control_or_data | ddr4_rtl_0_ba，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_bg` | output | [0:0] | glblclk | control_or_data | ddr4_rtl_0_bg，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_ck_c` | output | [0:0] | glblclk | control_or_data | ddr4_rtl_0_ck_c，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_ck_t` | output | [0:0] | glblclk | control_or_data | ddr4_rtl_0_ck_t，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_cke` | output | [0:0] | glblclk | control_or_data | ddr4_rtl_0_cke，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_cs_n` | output | [0:0] | glblclk | control_or_data | ddr4_rtl_0_cs_n，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_dm_n` | inout | [3:0] | glblclk | control_or_data | ddr4_rtl_0_dm_n，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_dq` | inout | [31:0] | glblclk | control_or_data | ddr4_rtl_0_dq，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_dqs_c` | inout | [3:0] | glblclk | control_or_data | ddr4_rtl_0_dqs_c，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_dqs_t` | inout | [3:0] | glblclk | control_or_data | ddr4_rtl_0_dqs_t，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_odt` | output | [0:0] | glblclk | control_or_data | ddr4_rtl_0_odt，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_reset_n` | output | 1 | glblclk | control_or_data | ddr4_rtl_0_reset_n，语义及握手见本模块周期行为 |
| `ddr4_rtl_0_act_n` | output | 1 | glblclk | control_or_data | ddr4_rtl_0_act_n，语义及握手见本模块周期行为 |

## 5. 周期行为与延迟

- 新增sync_fpga输入对应J8/AC13，原有ADC、算法、DDR4 MT40A512M16HA-083E和PCIe Gen3x8配置保持。
- BD将参数/状态导出至顶层，capture_window_config完成PCIe/UI/ADC间配置握手；窗口写端仅保存选中数据。
- BD新增capture_raw_adc_0，连接配置握手的主机模式输入；模式随START送达ADC后保持。原始路径直接接jesd_rx_unpack的cha_sample0/1和adc_data_valid，绕过正交解调/CORDIC，算法仍可由ILA独立观察。
- 默认幅相保持原32位样点格式；原始CHA采用14位符号扩展为16位，DDR槽仅尾部对齐32字节。两种路径共用原u_fifo/u_writer/FDMA和PCIe，外部引脚与时钟不变。
- 板载 100 MHz 经 `ddr_dci_startup` 产生一次 DCIRESET 复位，等待 LOCKED 三级同步后释放 MIG。BD `sysrst_n` 实际为高有效，连接 `ddr_sys_reset`；不能按端口后缀误接成低有效。采集侧仍由 MIG 校准完成条件产生原有复位。
- 首1MiB邮箱布局保留；活动XPR改用window_capture_writer和capture_window_config。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/top_window-contract.svg)

- WaveJSON：[top_window-contract.json5](waveforms/top_window-contract.json5)

## 7. 边界、反压与错误

- STOP/配置/触发交界按文档优先级处理；半帧不作为正常帧发布。
- 环尾、32位累计游标回卷、参数非法和总线反压须有对应验证。

## 8. CDC 与综合约束

- 保留项目复位、数据格式及FDMA握手合同，旧公开接口不因通用命名规则而改名。
- 跨域多位配置使用稳定载荷握手；异步同步脉冲仅第一同步级设输入false-path。
- 频率计源域 Gray 寄存及三级同步、窗口状态源域寄存、DCI 启动顺序见各模块规范。SPI 外部时序按器件建立/保持时间及明确的板级偏斜预算约束；SYSREF 与 ADC SYNC 的板端相位需另行确认。
- 本合同不宣称实现时序或上板验证已经通过。

## 9. 验证与验收

- tb_window_capture：真实XPM/FIFO，独立采样点黄金值，窗口、延迟、满环和ACK。
- AXI-Lite协议回归及静态BD/IP-XACT/XPR/XDC核对。
- 原生技能门禁与本地Vivado检查分开记录，不用静态解析代替仿真。

## 10. 可追溯性

- 规格模块：`top`
- RTL 路径：`top.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。
