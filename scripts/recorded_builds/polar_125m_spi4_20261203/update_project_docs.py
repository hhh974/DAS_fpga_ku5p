"""镜像发布成功后更新活动文档的构建入口，保留历史验证报告。"""
from pathlib import Path
import json

root = Path('D:/vivado_project/H7_KU5P')
info = json.loads((root / '_report/b5/output/build_info.json').read_text(encoding='utf8'))
assert info['publication_ready']
assert (root / 'releases/polar_125m_spi4_20261203/manifest.json').is_file()

def replace_once(text, old, new):
    assert text.count(old) == 1, old
    return text.replace(old, new)

path = root / 'README.md'
text = path.read_text(encoding='utf8')
text = replace_once(text, '此前发布 BIT 不包含这些功能，本次尚未生成新 BIT。',
    '配套 BIT/LTX/SPIx4 BIN 与新上位机已生成，见 [本次发布](releases/polar_125m_spi4_20261203/README.md)；旧镜像不兼容。')
start = text.index('最新已记录构建为 **PCIe LED')
end = text.index('\n## 验证入口', start)
text = text[:start] + f'''最新已记录构建为 **125 MS/s 幅相 / 会话接口 2 / SPI x4**，源码提交 `{info['source_commit']}`，发布标识 `polar_125m_spi4_20261203`。BIT 头实际生成时间为 `{info['bit_header']['c']} {info['bit_header']['d']}`。

[构建记录](verification/POLAR_125M_SPI4_BUILD_20261203.md)记录了完整综合、实现和文件校验通过；WNS `{info['timing']['wns_ns']:+.3f} ns`，WHS `{info['timing']['whs_ns']:+.3f} ns`。本轮检查修复了 INIT/FIFO 复位组合路径的 CDC-10，修复后真实 FIFO 仿真及最终 CDC 检查通过。**尚未下载硬件或验证 Flash 启动。** 原生严格风格门禁未全部通过，外部引脚时序和实际采集性能仍需上板确认。

约 10 km 可从 50000 源点/100 μs 开始验证，幅相输出 12500 点；默认仍是 5000 源点/10 μs。配套文件、完整 Qt 运行目录及上板步骤见 [发布入口](releases/polar_125m_spi4_20261203/README.md)。

原始证据保存在 `_report/b5/`；发布入口提供 SHA-256 校验的本机副本和 Git 管理的清单。二进制、完整报告及归档资料不在 Git 中，仅克隆仓库不会取得这些本机文件。
''' + text[end:]
path.write_text(text, encoding='utf8')

path = root / 'releases/README.md'
text = path.read_text(encoding='utf8')
start = text.index('[PCIe LED / 可选原始 CHA')
end = text.index('\n## 历史版本', start)
text = text[:start] + '[125 MS/s 幅相 / 会话接口 2 / SPI x4](polar_125m_spi4_20261203/README.md)。包含复位 CDC 修复、配套 BIT/LTX/BIN、Qt 上位机和上板说明。完整构建、时序与文件校验通过，尚未上板；旧主机/旧镜像不能混用。\n' + text[end:]
text = replace_once(text, '最新已记录构建，使用其配套 BIT、LTX、BIN、PRM',
    '历史原始 CHA 版本，不含新会话接口与 125 MS/s 幅相；仅使用其历史配套文件')
path.write_text(text, encoding='utf8')

path = root / 'scripts/README.md'
text = path.read_text(encoding='utf8')
text = replace_once(text, '## 已使用的构建流程快照\n',
    '## 已使用的构建流程快照\n\n[125 MS/s / 会话接口 2 / SPI x4 快照](recorded_builds/polar_125m_spi4_20261203/README.md)保存本次复位 CDC 修复后的隔离构建、检查和发布脚本。包含源文件备份/推广守卫、真实 FIFO CDC 对比、最终物理检查及镜像一致性校验。实际验证见 [构建记录](../verification/POLAR_125M_SPI4_BUILD_20261203.md)。\n')
text = replace_once(text, '验证会话CDC及真实FIFO集成链。', '验证复位边界、会话CDC及真实FIFO集成链。')
path.write_text(text, encoding='utf8')

path = root / 'uisrc/06_ddr4_capture/README.md'
text = path.read_text(encoding='utf8')
old = '本次保留FIR、CORDIC及所有物理时钟和XDC，在窗口组包处抽取；下面列出的历史发布包不包含本次功能。'
new = '本次保留FIR、CORDIC及所有物理时钟和XDC，在窗口组包处抽取。配套 [SPIx4发布](../../releases/polar_125m_spi4_20261203/README.md)已生成并通过完整实现和文件校验，尚未上板。上板前检查还修复了INIT/FIFO复位CDC：新增capture_adc_reset由ADC域单一寄存器驱动，基础复位异步拉低，释放和INIT响应在ADC边沿更新；会话仍等待清理握手及ready，正常数据流水线不变。见 [构建记录](../../verification/POLAR_125M_SPI4_BUILD_20261203.md)。'
text = replace_once(text, old, new)
text = replace_once(text, '后续 PCIe LED / SPI x4 构建已经生成包含可选原始 CHA 的新 BIT、LTX 和 BIN，',
    '历史 PCIe LED / SPI x4 构建曾生成可选原始 CHA 的 BIT、LTX 和 BIN（不含新会话和抽取功能），')
path.write_text(text, encoding='utf8')

path = root / 'docs/SESSION_PROTOCOL_20261202.md'
text = path.read_text(encoding='utf8')
text = replace_once(text, '此次不生成 BIT，不应使用旧烧录文件验证新功能。',
    '配套 [2026-12-03 SPIx4发布](../releases/polar_125m_spi4_20261203/README.md)已生成；必须使用本版BIT和新主机，不能使用旧烧录文件验证新功能。')
text = replace_once(text, '硬件链路、实盘吞吐和新的布局布线/时序仍需后续验证。',
    '本版完整布局布线/时序及INIT/FIFO复位CDC修复验证见 [构建记录](../verification/POLAR_125M_SPI4_BUILD_20261203.md)。硬件链路、外部引脚时序、实盘吞吐和Flash启动仍需上板验证。')
path.write_text(text, encoding='utf8')
print('PASS updated five project documentation entry points; historical test reports retained')
