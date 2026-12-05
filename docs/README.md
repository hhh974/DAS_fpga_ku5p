# 协议文档入口

当前源码采用125 MS/s幅相窗口：幅相状态协议6、原始CHA状态协议5，会话接口2。当前权威说明为[文本协议](SESSION_PROTOCOL_20261202.md)及[采集合同](../uisrc/06_ddr4_capture/README.md)，尚未生成配套新BIT。下列Word 1.1与其哈希清单保留为会话接口1的历史记录，不包含本次四倍抽取及0xCC采样率字段。

| 文档 | 版本与用途 |
| --- | --- |
| [软硬件交互协议 Word](H7_DAS_Software_Hardware_Protocol_20261202.docx) | 历史1.1版，12页；完整寄存器、快照、INIT、ACK64、数据格式和操作示例。 |
| [会话接口说明](SESSION_PROTOCOL_20261202.md) | 当前会话功能的文本协议，便于软件开发检索。 |
| [双偏振原始数据采集架构方案](POLARIZATION_DIVERSITY_RAW_ARCHITECTURE_20261205.md) | 待实施方案；CHA/CHB 双路 500 MS/s RAW、DDR 环、会话接口 3、模块改动及验收计划。 |
| [历史Word依据及校验清单](DAS_PROTOCOL_SOURCES_20261202.json) | Word校验值及依据源码哈希。 |
| [本次文档更新记录](../verification/DAS_PROTOCOL_DOC_UPDATE_20261202.md) | 源码核对、版面检查与修改边界。 |
| [历史1.0版 Word](H7_DAS_Software_Hardware_Protocol_20261126.docx) | 协议2/3，DDR ACK及新进程恢复限制为当时设计，不能按其操作当前会话接口。 |
| [工程目录说明](PROJECT_LAYOUT.md) | 源码、发布及历史资料的存放位置。 |
