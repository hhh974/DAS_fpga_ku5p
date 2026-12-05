# tb_raw_xy_capture 自检规格

真实XPM与厂商FIFO模型；逐字节核对X/Y交织，N=8/16/24/5000/50000/251200，环回卷、延迟未读保护、满环检测沿策略、首末源错误、永久断供和FIFO溢出。

本testbench无外部模块端口；内部时钟、复位、激励和断言构成验证接口。
测试使用绝对路径输出目录保存compile/elaborate/simulate日志；出现fatal或无PASS均失败。
FIFO证据需区分厂商行为模型（不模拟同步延迟）和综合后功能网表。

## 时序与完成合同

```wavedrom
{"signal":[{"name":"clock","wave":"p......."},{"name":"reset_n","wave":"0.1....."},{"name":"stimulus","wave":"0..1.0.."},{"name":"check_completion","wave":"0.....10"},{"name":"PASS","wave":"0......1"}]}
```

图为场景步骤，具体等待周期由握手决定；只有所有断言完成才打印PASS。
文本和WaveJSON已保存，SVG渲染尚未完成，不声称原生规格门禁通过。
