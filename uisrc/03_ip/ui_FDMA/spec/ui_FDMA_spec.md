# ui_FDMA 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/03_ip/ui_FDMA/ui_FDMA.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 保持原4KiB突发边界、outstanding及请求/数据握手。
- 非OKAY的B握手当拍反馈并锁存，直到下个请求接单。已发事务继续送足W并收齐B。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| M_AXI_ID_WIDTH | `1` | ID位宽，demo中没用到 |
| M_AXI_ID | `0` | ID，demo中没用到 |
| M_AXI_ADDR_WIDTH | `32` | 内存地址位宽 |
| M_AXI_DATA_WIDTH | `256` | AXI总线的数据位宽 |
| M_AXI_BUSRT_LEN | `128` | AXI总线的burst大小，本设计最大支持256 |
| M_AXI_OUTSTANDING | `4` | 读写通道outstanding在途事务深度 |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| I_fdma_waddr | input | `[M_AXI_ADDR_WIDTH-1:0]` | FDMA写通道地址 |
| I_fdma_wareq | input | `1` | FDMA写通道请求 |
| I_fdma_wsize | input | `[15:0]` | FDMA写通道一次FDMA的传输大小 |
| O_fdma_wbusy | output | `1` | FDMA处于BUSY状态，AXI总线正在写操作 |
| I_fdma_wdata | input | `[M_AXI_DATA_WIDTH-1:0]` | FDMA写数据 |
| I_fdma_wvalid | input | `1` | FDMA写数据有效(用户->FDMA) |
| O_fdma_wready | output | `1` | FDMA写准备好，用户可以写数据(FDMA->用户) |
| I_fdma_raddr | input | `[M_AXI_ADDR_WIDTH-1:0]` | FDMA读通道地址 |
| I_fdma_rareq | input | `1` | FDMA读通道请求 |
| I_fdma_rsize | input | `[15:0]` | FDMA读通道一次FDMA的传输大小 |
| O_fdma_rbusy | output | `1` | FDMA处于BUSY状态，AXI总线正在读操作 |
| O_fdma_rdata | output | `[M_AXI_DATA_WIDTH-1:0]` | FDMA读数据 |
| O_fdma_rvalid | output | `1` | FDMA读有效(FDMA->用户) |
| I_fdma_rready | input | `1` | FDMA读准备好，用户可以读数据(用户->FDMA) |
| M_AXI_ACLK | input | `1` | M_AXI_ACLK |
| M_AXI_ARESETN | input | `1` | M_AXI_ARESETN |
| M_AXI_AWID | output | `[M_AXI_ID_WIDTH-1:0]` | M_AXI_AWID |
| M_AXI_AWADDR | output | `[M_AXI_ADDR_WIDTH-1:0]` | M_AXI_AWADDR |
| M_AXI_AWLEN | output | `[7 : 0]` | M_AXI_AWLEN |
| M_AXI_AWSIZE | output | `[2 : 0]` | M_AXI_AWSIZE |
| M_AXI_AWBURST | output | `[1 : 0]` | M_AXI_AWBURST |
| M_AXI_AWLOCK | output | `1` | M_AXI_AWLOCK |
| M_AXI_AWCACHE | output | `[3 : 0]` | M_AXI_AWCACHE |
| M_AXI_AWPROT | output | `[2 : 0]` | M_AXI_AWPROT |
| M_AXI_AWQOS | output | `[3 : 0]` | M_AXI_AWQOS |
| M_AXI_AWVALID | output | `1` | M_AXI_AWVALID |
| M_AXI_AWREADY | input | `1` | M_AXI_AWREADY |
| M_AXI_WDATA | output | `[M_AXI_DATA_WIDTH-1:0]` | M_AXI_WDATA |
| M_AXI_WSTRB | output | `[M_AXI_DATA_WIDTH/8-1:0]` | M_AXI_WSTRB |
| M_AXI_WLAST | output | `1` | M_AXI_WLAST |
| M_AXI_WVALID | output | `1` | M_AXI_WVALID |
| M_AXI_WREADY | input | `1` | M_AXI_WREADY |
| M_AXI_BID | input | `[M_AXI_ID_WIDTH-1:0]` | M_AXI_BID |
| M_AXI_BRESP | input | `[1 : 0]` | M_AXI_BRESP |
| M_AXI_BVALID | input | `1` | M_AXI_BVALID |
| M_AXI_BREADY | output | `1` | M_AXI_BREADY |
| M_AXI_ARID | output | `[M_AXI_ID_WIDTH-1:0]` | M_AXI_ARID |
| M_AXI_ARADDR | output | `[M_AXI_ADDR_WIDTH-1:0]` | M_AXI_ARADDR |
| M_AXI_ARLEN | output | `[7 : 0]` | M_AXI_ARLEN |
| M_AXI_ARSIZE | output | `[2 : 0]` | M_AXI_ARSIZE |
| M_AXI_ARBURST | output | `[1 : 0]` | M_AXI_ARBURST |
| M_AXI_ARLOCK | output | `1` | M_AXI_ARLOCK |
| M_AXI_ARCACHE | output | `[3 : 0]` | M_AXI_ARCACHE |
| M_AXI_ARPROT | output | `[2 : 0]` | M_AXI_ARPROT |
| M_AXI_ARQOS | output | `[3 : 0]` | M_AXI_ARQOS |
| M_AXI_ARVALID | output | `1` | M_AXI_ARVALID |
| M_AXI_ARREADY | input | `1` | M_AXI_ARREADY |
| M_AXI_RID | input | `[M_AXI_ID_WIDTH-1:0]` | M_AXI_RID |
| M_AXI_RDATA | input | `[M_AXI_DATA_WIDTH-1:0]` | M_AXI_RDATA |
| M_AXI_RRESP | input | `[1 : 0]` | M_AXI_RRESP |
| M_AXI_RLAST | input | `1` | M_AXI_RLAST |
| M_AXI_RVALID | input | `1` | M_AXI_RVALID |
| M_AXI_RREADY | output | `1` | M_AXI_RREADY |
| O_fdma_werror | output | `1` | 本事务非OKAY应答，保持至下一请求接单 |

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
