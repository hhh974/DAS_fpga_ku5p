# system_wrapper 模块规格

双偏振工程合同，2026-12-05。RTL：`project_1.gen/sources_1/bd/system/hdl/system_wrapper.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 由Vivado生成。新增完整模式/写错误外部端口，响应扩为896位；数据路径不添加寄存周期。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| O_fdma_werror_0 | output | `1` | O_fdma_werror_0 |
| S_FDMA_0_i_fdma_raddr | input | `[31:0]` | S_FDMA_0_i_fdma_raddr |
| S_FDMA_0_i_fdma_rareq | input | `1` | S_FDMA_0_i_fdma_rareq |
| S_FDMA_0_i_fdma_rready | input | `1` | S_FDMA_0_i_fdma_rready |
| S_FDMA_0_i_fdma_rsize | input | `[15:0]` | S_FDMA_0_i_fdma_rsize |
| S_FDMA_0_i_fdma_waddr | input | `[31:0]` | S_FDMA_0_i_fdma_waddr |
| S_FDMA_0_i_fdma_wareq | input | `1` | S_FDMA_0_i_fdma_wareq |
| S_FDMA_0_i_fdma_wdata | input | `[255:0]` | S_FDMA_0_i_fdma_wdata |
| S_FDMA_0_i_fdma_wsize | input | `[15:0]` | S_FDMA_0_i_fdma_wsize |
| S_FDMA_0_i_fdma_wvalid | input | `1` | S_FDMA_0_i_fdma_wvalid |
| S_FDMA_0_o_fdma_rbusy | output | `1` | S_FDMA_0_o_fdma_rbusy |
| S_FDMA_0_o_fdma_rdata | output | `[255:0]` | S_FDMA_0_o_fdma_rdata |
| S_FDMA_0_o_fdma_rvalid | output | `1` | S_FDMA_0_o_fdma_rvalid |
| S_FDMA_0_o_fdma_wbusy | output | `1` | S_FDMA_0_o_fdma_wbusy |
| S_FDMA_0_o_fdma_wready | output | `1` | S_FDMA_0_o_fdma_wready |
| capture_busy_0 | input | `1` | capture_busy_0 |
| capture_data_mode_0 | output | `[31:0]` | capture_data_mode_0 |
| capture_empty_0 | input | `1` | capture_empty_0 |
| capture_raw_adc_0 | output | `1` | capture_raw_adc_0 |
| capture_ready_0 | input | `1` | capture_ready_0 |
| capture_start_0 | output | `1` | capture_start_0 |
| capture_status_0 | input | `[31:0]` | capture_status_0 |
| capture_stop_0 | output | `1` | capture_stop_0 |
| ddr4_rtl_0_act_n | output | `1` | ddr4_rtl_0_act_n |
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
| fdma_rstn | output | `1` | fdma_rstn |
| msi_enable_0 | output | `1` | msi_enable_0 |
| msi_vector_width_0 | output | `[2:0]` | msi_vector_width_0 |
| pcie_7x_mgt_rtl_0_rxn | input | `[7:0]` | pcie_7x_mgt_rtl_0_rxn |
| pcie_7x_mgt_rtl_0_rxp | input | `[7:0]` | pcie_7x_mgt_rtl_0_rxp |
| pcie_7x_mgt_rtl_0_txn | output | `[7:0]` | pcie_7x_mgt_rtl_0_txn |
| pcie_7x_mgt_rtl_0_txp | output | `[7:0]` | pcie_7x_mgt_rtl_0_txp |
| pcie_axi_clk | output | `1` | pcie_axi_clk |
| pcie_axi_rstn | output | `1` | pcie_axi_rstn |
| pcie_refclk | input | `1` | pcie_refclk |
| pcie_refclk_gt | input | `1` | pcie_refclk_gt |
| reset_rtl_0 | input | `1` | reset_rtl_0 |
| session_busy_0 | input | `1` | session_busy_0 |
| session_payload_0 | output | `[231:0]` | session_payload_0 |
| session_request_0 | output | `1` | session_request_0 |
| session_response_0 | input | `[895:0]` | session_response_0 |
| sysclk | input | `1` | sysclk |
| sysrst_n | input | `1` | sysrst_n |
| trigger_delay_0 | output | `[31:0]` | trigger_delay_0 |
| ui_clk | output | `1` | ui_clk |
| user_lnk_up_0 | output | `1` | user_lnk_up_0 |
| usr_irq_ack_0 | output | `[0:0]` | usr_irq_ack_0 |
| usr_irq_req_0 | input | `[0:0]` | usr_irq_req_0 |
| window_samples_0 | output | `[31:0]` | window_samples_0 |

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
