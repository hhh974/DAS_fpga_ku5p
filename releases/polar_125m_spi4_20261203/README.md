# 125 MS/s 幅相 / 会话接口 2 / SPI x4

功能源码提交：`523d4a55e02a121b204a8dfc6e5a4a32efb590f9`；器件 `xcku5p-ffvb676-2-i`，Vivado 2026.1。任务开始于 2026-12-02；本版加入会话 INIT/FIFO 复位 CDC 修复后于 2026-12-03 重建，BIT 头实际生成时间为 `2026/12/03 04:15:01`。

## 上板文件

本分支的 `board_files/` 已包含同次实现的以下三个文件。使用 Git 克隆或在 GitHub 选择本分支后点击 **Code → Download ZIP**，均可取得；单个文件页面可点击下载原始文件。

- [BIT：JTAG 下载](board_files/H7_DAS_125M_20261203_spi4.bit)
- [LTX：Hardware Manager 关联的 ILA 探针](board_files/H7_DAS_125M_20261203_spi4.ltx)
- [SPIx4 BIN：MT25QU256 Flash 镜像](board_files/H7_DAS_125M_20261203_spi4_mt25qu256.bin)
- [三文件 SHA-256 校验表](board_files/SHA256SUMS.txt)
- [上板说明](../../scripts/recorded_builds/polar_125m_spi4_20261203/BOARD_TEST_README.txt)

这三个文件从原发布目录逐字节复制，文件长度与 SHA-256 均与 [原发布清单](manifest.json) 一致；文件名和原始内容未改变。在 `board_files/` 目录下可用 PowerShell 执行 `Get-FileHash .\*.bit, .\*.ltx, .\*.bin -Algorithm SHA256`，与校验表比较。LTX 留在电脑上供 Hardware Manager 使用，不烧入 Flash。

仅本机提供的 [完整上板包](artifacts/H7_DAS_125M_20261203_spi4_board_files.zip) 还包含 PRM、routed DCP、配套新 Qt 上位机及运行库、检查报告。该 ZIP 和 [配套上位机](artifacts/output/host_capture_control/capture_control.exe) 未上传 GitHub；需要主机采集时可按 [上位机说明](../../host/H7_CaptureControl/README.md) 从本分支源码构建，或另行取得完整运行目录。完整包解压后保留整个 `host_capture_control` 文件夹。

Flash 为 MT25QU256ABA1EW9-0SIT / `mt25qu256-spi-x1_x2_x4`，容量 32 MiB，SPIx4，起始地址 0x00000000，配置频率 31.9 MHz。先通过 JTAG 验证功能，再执行 Flash Program/Verify 和掉电启动检查。本轮未操作硬件。

幅相 CAP1 版本 6、RAW 版本 5、会话快照接口 2。旧 BIT、旧上位机不能混用。约 10 km 窗口设源点数 50000，即约 100 μs、幅相输出 12500 点；默认仍为 5000 源点/10 μs。

## 结果与证据

完整综合/实现已通过；WNS `+0.100 ns`，WHS `+0.002 ns`，WPWS `+0.000 ns`。setup/hold/pulse 失败端点均为 0，无未约束的内部端点；DRC 无 Error/Critical，CDC 无 Critical，总线偏斜通过。LTX UUID、探针布局和 BIT/BIN 配置负载逐字节匹配。

上板前检查发现并修复 INIT 与基础复位组合后跨入 FIFO 的 CDC-10。复位改由 ADC 域单一寄存器驱动，基础复位仍可异步拉低，释放/INIT 响应在 ADC 边沿更新；正常采样流水线不变。真实 FIFO 对比从 1 项 Critical 降到 0，修复后 3 个 xsim 场景通过，包含复位边界和完整会话集成。

另有本任务修复前 9 个场景覆盖未改动的基础模块和 10 km 数据路径。此前的 13 个场景和 Qt 52 项回归见[功能验证](../../verification/POLAR_DECIMATION_VALIDATION_20261202.md)，其证据未冒充修复后的全量仿真。主机源码逐字节一致。原生严格风格门禁未全部通过；板外时序、实际光学/PCIe/DDR/DMA 性能与 Flash 启动仍需上板确认。

- [完整构建记录](../../verification/POLAR_125M_SPI4_BUILD_20261203.md)
- [发布清单](manifest.json)：所有成员的长度与 SHA-256。
- [成员校验表](SHA256SUMS.txt)：路径相对 `artifacts/output/` 或解压目录。
- [构建脚本快照](../../scripts/recorded_builds/polar_125m_spi4_20261203/README.md)

ZIP SHA-256：`4df9258207fe01b30d899d5747892393a6453dacb5a8184ad2f75a1aad61d4cb`。ZIP CRC 和全部 86 个成员已回读校验，发布副本再次核对 SHA-256。

本分支 Git 管理 `board_files/` 内的 BIT、LTX、SPIx4 BIN 和三文件校验表；其余二进制与完整运行证据仍保存在本机 `artifacts/` 和 `_report/b5/`，未纳入 Git。本次发布文件不改动 RTL、工程配置或原始构建清单，未重新生成 BIT/BIN，也未进行硬件下载或 Flash 烧写。
