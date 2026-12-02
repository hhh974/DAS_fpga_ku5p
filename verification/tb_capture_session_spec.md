# tb_capture_session 验证规格

RTL：`tb_capture_session.v`。用途：会话快照与采样率原子性。无外部模块端口；本文件描述验证激励，不属于可综合设计。

## 时钟与复位

host_clk为250MHz、ui_clk约333.33MHz、adc_clk约238.10MHz；含ADC停钟故障。

## 黄金值与边界

检查640位快照冻结、接口2和word19采样率与模式一致；比较完整64位计数和128位会话ID。

非法ACK、忙INIT、未读INIT、超时、主机复位和ADC停钟都不能假报成功。

## 时序合同

```text
请求 → UI检查/执行 → 同沿冻结模式/采样率/计数 → 主机完整接收 → 保持响应
```

出现不匹配或超时执行 `$fatal`；达到全部检查点才输出PASS。xsim实际运行证据见 `POLAR_DECIMATION_VALIDATION_20261202.md`，不把规格说明当作仿真通过。
