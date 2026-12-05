# axi_lite_reg_slave_lite_v1_0_S00_AXI 模块规格

双偏振工程合同，2026-12-05。RTL：`ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg_slave_lite_v1_0_S00_AXI.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- WSTRB合并后完整校验mode=0/1/2；高位非法值不得截断。
- mode/N/D改变要求非busy且empty，拒绝保留旧值。0x28/2C/30能力为3/28/7；0x80..EC覆盖28字，R反压期间保持数据和响应。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| C_S_AXI_DATA_WIDTH | `32` |  |
| C_S_AXI_ADDR_WIDTH | `12` |  |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| capture_start | output | `1` | 有效 START 写事务产生的单拍命令 |
| capture_stop | output | `1` | 有效 STOP 写事务产生的单拍命令 |
| S_AXI_ACLK | input | `1` | AXI-Lite 所属时钟 |
| S_AXI_ARESETN | input | `1` | AXI-Lite 低有效同步复位 |
| S_AXI_AWADDR | input | `[C_S_AXI_ADDR_WIDTH-1:0]` | 写寄存器字节偏移，完整译码避免地址别名 |
| S_AXI_AWPROT | input | `[2:0]` | AXI 保护属性，当前寄存器不区分权限 |
| S_AXI_AWVALID | input | `1` | 写地址有效；与 READY 同周期完成握手 |
| S_AXI_AWREADY | output | `1` | 写地址可接收；反压期间发送方保持载荷 |
| S_AXI_WDATA | input | `[C_S_AXI_DATA_WIDTH-1:0]` | 写入寄存器或命令的32位数据 |
| S_AXI_WSTRB | input | `[C_S_AXI_DATA_WIDTH/8-1:0]` | 写数据字节使能，零掩码不改变可写寄存器 |
| S_AXI_WVALID | input | `1` | 写数据有效；与 READY 同周期完成握手 |
| S_AXI_WREADY | output | `1` | 写数据可接收；反压期间发送方保持载荷 |
| S_AXI_BRESP | output | `[1:0]` | 写响应：合法操作 OKAY，否则 SLVERR |
| S_AXI_BVALID | output | `1` | 写响应有效；与 READY 同周期完成握手 |
| S_AXI_BREADY | input | `1` | 写响应可接收；反压期间发送方保持载荷 |
| S_AXI_ARADDR | input | `[C_S_AXI_ADDR_WIDTH-1:0]` | 读寄存器字节偏移，完整译码避免地址别名 |
| S_AXI_ARPROT | input | `[2:0]` | AXI 保护属性，当前寄存器不区分权限 |
| S_AXI_ARVALID | input | `1` | 读地址有效；与 READY 同周期完成握手 |
| S_AXI_ARREADY | output | `1` | 读地址可接收；反压期间发送方保持载荷 |
| S_AXI_RDATA | output | `[C_S_AXI_DATA_WIDTH-1:0]` | 寄存器读取快照，反压期间保持 |
| S_AXI_RRESP | output | `[1:0]` | 读响应：合法映射 OKAY，否则 SLVERR |
| S_AXI_RVALID | output | `1` | 读数据有效；与 READY 同周期完成握手 |
| S_AXI_RREADY | input | `1` | 读数据可接收；反压期间发送方保持载荷 |
| window_samples | output | `[31:0]` | 当前窗口样点数，复位5000点 |
| trigger_delay | output | `[31:0]` | 当前触发延迟，单位4ns，复位0 |
| capture_busy | input | `1` | 配置、武装、采样或排空未结束 |
| capture_ready | input | `1` | DDR 邮箱已就绪 |
| capture_empty | input | `1` | 已发布帧全部消费且采集链空闲 |
| capture_status | input | `[31:0]` | 主机时钟域状态快照，供0x10读取 |
| capture_raw_adc | output | `1` | 模式输出 |
| session_request | output | `1` | 命令提交脉冲 |
| session_payload | output | `[231:0]` | 序号32 操作8 会话128 ACK64 |
| session_busy | input | `1` | 跨域请求正在执行 |
| session_response | input | `[895:0]` | 二十八个只读返回字 |
| capture_data_mode | output | `[31:0]` | 完整模式寄存器 |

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
