# tb_window_config 验证规格

RTL：`tb_window_config.v`。用途：运行时帧几何独立检查。无外部模块端口；本文件描述验证激励，不属于可综合设计。

## 时钟与复位

host_clk约199.76MHz、ui_clk约333.11MHz、clk_adc为250MHz，同步复位。

## 黄金值与边界

用仿真原生64位除法和取模作为黄金值，不复制RTL逐位除法/乘法。

15组布局覆盖幅相尾拍、RAW、完整2GiB边界、累计32位回卷、最大延迟和旧帧未读时的模式切换拒绝。

## 时序合同

```text
START锁定 → UI计算跨度/槽数/地址 → ADC整包到达 → STOP排空
```

出现不匹配或超时执行 `$fatal`；达到全部检查点才输出PASS。xsim实际运行证据见 `POLAR_DECIMATION_VALIDATION_20261202.md`，不把规格说明当作仿真通过。
