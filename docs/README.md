# 协议文档入口

当前开发分支增加双偏振 RAW 模式 2，使用会话接口 3 和 28 字快照；最新实现合同为[双偏振工程说明](POLARIZATION_XY_ENGINEERING.md)，验证范围见[验证记录](../verification/POLARIZATION_XY_VALIDATION.md)。单路幅相/RAW 数据合同保留。历史会话接口 2 文本及 Word 1.1 不包含双路功能，历史位流和 Qt 程序不能作为本分支的配套发布物。

| 文档 | 版本与用途 |
| --- | --- |
| [软硬件交互协议 Word](H7_DAS_Software_Hardware_Protocol_20261202.docx) | 历史1.1版，12页；完整寄存器、快照、INIT、ACK64、数据格式和操作示例。 |
| [双偏振工程说明](POLARIZATION_XY_ENGINEERING.md) | 当前分支模式 2、V3 寄存器、故障恢复、构建及验证入口。 |
| [会话接口说明](SESSION_PROTOCOL_20261202.md) | 历史 V2 文本协议，保留操作及旧字段的设计背景。 |
| [双偏振原始数据采集架构方案](POLARIZATION_DIVERSITY_RAW_ARCHITECTURE_20261205.md) | 已按八项审查修订，V3 尚未冻结；双路 RAW、故障恢复、配置原子提交、累计 FIFO 预算及分级验收。 |
| [历史Word依据及校验清单](DAS_PROTOCOL_SOURCES_20261202.json) | Word校验值及依据源码哈希。 |
| [本次文档更新记录](../verification/DAS_PROTOCOL_DOC_UPDATE_20261202.md) | 源码核对、版面检查与修改边界。 |
| [历史1.0版 Word](H7_DAS_Software_Hardware_Protocol_20261126.docx) | 协议2/3，DDR ACK及新进程恢复限制为当时设计，不能按其操作当前会话接口。 |
| [工程目录说明](PROJECT_LAYOUT.md) | 源码、发布及历史资料的存放位置。 |
