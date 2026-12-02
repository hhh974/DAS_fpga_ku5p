# tb_session_window 验证规格

RTL：`tb_session_window.v`。用途：会话与真实FIFO窗口集成。无外部模块端口；本文件描述验证激励，不属于可综合设计。

## 时钟与复位

PCIe、UI、ADC采用不同相位时钟；INIT通过各域原同步复位清理采集状态。

ADC 采集复位使用实际 `capture_adc_reset`，与顶层一样增加一级局部复位寄存，检查原 INIT 返回确认、FIFO 恢复和重新采集流程仍然成立。

## 黄金值与边界

通过AXI-Lite发INIT、START、STOP、ACK；独立黄金源索引验证125MS/s幅相和500MS/s RAW。

有未读帧拒绝INIT；完整清理游标；旧会话ACK拒绝；再次START保留计数；布局、DDR地址和发布顺序正确。

## 时序合同

```text
INIT → START → 窗口/DDR完成 → STOP → ACK → INIT新会话
```

出现不匹配或超时执行 `$fatal`；达到全部检查点才输出PASS。xsim实际运行证据见 `POLAR_DECIMATION_VALIDATION_20261202.md`，不把规格说明当作仿真通过。
