# tb_jesd_error_alignment 自检规格

为数据和错误赋独立标签，遍历16个字节错误位，验证提前一拍加两级解包的对应关系；包含valid间断，不借用DUT内部索引生成期望值。

本testbench无外部模块端口；内部时钟、复位、激励和断言构成验证接口。
测试使用绝对路径输出目录保存compile/elaborate/simulate日志；出现fatal或无PASS均失败。
FIFO证据需区分厂商行为模型（不模拟同步延迟）和综合后功能网表。

## 时序与完成合同

```wavedrom
{"signal":[{"name":"clock","wave":"p......."},{"name":"reset_n","wave":"0.1....."},{"name":"stimulus","wave":"0..1.0.."},{"name":"check_completion","wave":"0.....10"},{"name":"PASS","wave":"0......1"}]}
```

图为场景步骤，具体等待周期由握手决定；只有所有断言完成才打印PASS。
文本和WaveJSON已保存，SVG渲染尚未完成，不声称原生规格门禁通过。
