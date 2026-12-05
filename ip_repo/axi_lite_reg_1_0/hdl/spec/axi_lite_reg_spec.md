# axi_lite_reg 模块规格

双偏振工程合同，2026-12-05。RTL：`ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 32位完整模式和896位响应直通到寄存器子模块，无新增时延。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| C_S00_AXI_DATA_WIDTH | `32` |  |
| C_S00_AXI_ADDR_WIDTH | `12` |  |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| capture_start | output | `1` | capture_start |
| capture_stop | output | `1` | capture_stop |
| s00_axi_aclk | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_aresetn | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_awaddr | input | `[C_S00_AXI_ADDR_WIDTH-1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_awprot | input | `[2 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_awvalid | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_awready | output | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_wdata | input | `[C_S00_AXI_DATA_WIDTH-1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_wstrb | input | `[(C_S00_AXI_DATA_WIDTH/8)-1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_wvalid | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_wready | output | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_bresp | output | `[1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_bvalid | output | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_bready | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_araddr | input | `[C_S00_AXI_ADDR_WIDTH-1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_arprot | input | `[2 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_arvalid | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_arready | output | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_rdata | output | `[C_S00_AXI_DATA_WIDTH-1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_rresp | output | `[1 : 0]` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_rvalid | output | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| s00_axi_rready | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| window_samples | output | `[31:0]` | Ports of Axi Slave Bus Interface S00_AXI |
| trigger_delay | output | `[31:0]` | Ports of Axi Slave Bus Interface S00_AXI |
| capture_busy | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| capture_ready | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| capture_empty | input | `1` | Ports of Axi Slave Bus Interface S00_AXI |
| capture_status | input | `[31:0]` | Ports of Axi Slave Bus Interface S00_AXI |
| capture_raw_adc | output | `1` | 模式输出 |
| session_request | output | `1` | 命令提交脉冲 |
| session_payload | output | `[231:0]` | 操作和会话载荷 |
| session_busy | input | `1` | 完整跨域往返尚未完成 |
| session_response | input | `[895:0]` | 完整返回快照 |
| capture_data_mode | output | `[31:0]` | 完整模式选择 |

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
