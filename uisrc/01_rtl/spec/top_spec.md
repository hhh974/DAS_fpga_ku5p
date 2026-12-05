# top 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/01_rtl/top.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 保留ADC250MHz/PCIe250MHz/UI300MHz与原复位拓扑、CHA DSP时延。
- 连接CHB、JESD低8字节错误、完整模式、896位快照、FDMA写错误。全局B错误只由基础UI复位清除。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| sys_clk_p | input | `1` | 来自板卡时钟，（差分100mhz） |
| sys_clk_n | input | `1` | sys_clk_n |
| jesd_clk_p | input | `1` | glbclk 用于core_clk,来自lmk 250mhz |
| jesd_clk_n | input | `1` | jesd_clk_n |
| jesd_sysref_p | input | `1` | 子类1同步 脉冲模式 来自lmk 7.8125mhz |
| jesd_sysref_n | input | `1` | jesd_sysref_n |
| GTH_REFCLK_P | input | `1` | refclk 用于物理层的GT 来自lmk 250mhz |
| GTH_REFCLK_N | input | `1` | GTH_REFCLK_N |
| GTH_RXP | input | `[   3: 0]` | 4lane  serdes速率10ghz |
| GTH_RXN | input | `[   3: 0]` | GTH_RXN |
| LMK04828_SPI_CS | output | `1` | lmk配置 |
| LMK04828_SPI_RESET | output | `1` | LMK04828_SPI_RESET |
| LMK04828_SPI_CLK | output | `1` | LMK04828_SPI_CLK |
| LMK04828_SPI_SDIO | output | `1` | LMK04828_SPI_SDIO |
| LMK04828_SYNC | output | `1` | LMK04828_SYNC |
| LMK04828_LD1 | input | `1` | lmk pll 锁定指示 |
| LMK04828_LD2 | input | `1` | lmk pll 锁定指示 |
| AD9694_SYNC1_P | output | `1` | yxw9694两个链路的sync |
| AD9694_SYNC2_P | output | `1` | output                              AD9694_SYNC1_N             , |
| AD9694_SPI_SCLK | output | `1` | yxw9694配置 |
| AD9694_SPI_CS | output | `1` | output                              AD9694_SYNC2_N             , |
| AD9694_SPI_SDIO | output | `1` | output                              AD9694_SYNC2_N             , |
| AD9694_SPI_PDWN | output | `1` | output                              AD9694_SYNC2_N             , |
| sync_fpga | input | `1` | J8外部同步脉冲输入，AC13/Bank84 |
| pcie_rxp | input | `[7:0]` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| pcie_rxn | input | `[7:0]` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| pcie_txp | output | `[7:0]` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| pcie_txn | output | `[7:0]` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| pcie_refclk_p | input | `1` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| pcie_refclk_n | input | `1` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| pcie_perst_n | input | `1` | PCIe Gen3 x8，lane 下标与板卡连接器编号一致。 |
| ddr4_rtl_0_adr | output | `[16:0]` | ddr4_rtl_0_adr |
| ddr4_rtl_0_ba | output | `[1:0]` | ddr4_rtl_0_ba |
| ddr4_rtl_0_bg | output | `[0:0]` | ddr4_rtl_0_bg |
| ddr4_rtl_0_ck_c | output | `[0:0]` | ddr4_rtl_0_ck_c |
| ddr4_rtl_0_ck_t | output | `[0:0]` | ddr4_rtl_0_ck_t |
| ddr4_rtl_0_cke | output | `[0:0]` | ddr4_rtl_0_cke |
| ddr4_rtl_0_cs_n | output | `[0:0]` | ddr4_rtl_0_cs_n |
| ddr4_rtl_0_dm_n | inout | `[3:0]` | ddr4_rtl_0_dm_n |
| ddr4_rtl_0_dq | inout | `[31:0]` | ddr4_rtl_0_dq |
| ddr4_rtl_0_dqs_c | inout | `[3:0]` | ddr4_rtl_0_dqs_c |
| ddr4_rtl_0_dqs_t | inout | `[3:0]` | ddr4_rtl_0_dqs_t |
| ddr4_rtl_0_odt | output | `[0:0]` | ddr4_rtl_0_odt |
| ddr4_rtl_0_reset_n | output | `1` | ddr4_rtl_0_reset_n |
| ddr4_rtl_0_act_n | output | `1` | ddr4_rtl_0_act_n |
| led_pcie_link | output | `1` | LED1 / D3 / AC16：链路建立 |
| led_pcie_reset_released | output | `1` | LED2 / D5 / AE18：PERST# 已释放 |

## 事件顺序图

事件顺序示意；跨域确认等待周期可变，精确边沿由模块行为文字及对应自检断言约束。

```wavedrom
{
  "signal": [
    {
      "name": "clock",
      "wave": "p......."
    },
    {
      "name": "request",
      "wave": "01.0...."
    },
    {
      "name": "busy",
      "wave": "0.1...0."
    },
    {
      "name": "transfer",
      "wave": "0..1.0.."
    },
    {
      "name": "response_error",
      "wave": "0....1.."
    },
    {
      "name": "published_P",
      "wave": "=.......",
      "data": [
        "故障事务不发布"
      ]
    }
  ]
}
```

## 边界与验证

- N=8、5000、251200；64位游标回卷；首末源周期错误；首末B错误；INIT迟到错误。
- 对应verification自检testbench、旧窗口及会话回归；工程BD校验和相关综合。
