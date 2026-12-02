# axi_lite_reg_slave_lite_v1_0_S00_AXI 模块规格

保持既有AXI-Lite地址/数据独立配对、WSTRB合并、响应反压和同步复位。原窗口控制接口见docs/SESSION_PROTOCOL_20261202.md。

新增session_request单拍输出、session_payload[231:0]锁定载荷、session_busy输入和session_response[639:0]冻结响应输入，均属于同一AXI时钟域。包装层一对一直通，无新增流水。

0x40..0x54暂存192位参数，0x18全字操作提交时将序号、操作和参数完整锁定；忙时拒绝参数与操作写。0x80..0xCC按固定32位切片读响应。顶层将管理busy加入START和参数修改的互斥条件。

```text
参数写 word0 word1 word2 word3 ACK低 ACK高
命令写                                  操作
request                                 一拍
busy                                    保持至执行完成
响应读                                                   冻结的20字
```

验证由tb_axi_lite_reg及tb_session_window覆盖总线时序和实际会话提交。
