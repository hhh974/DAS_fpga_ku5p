"""仅在发布校验通过后，整理上板压缩包及本地 Git 构建记录。"""
from pathlib import Path
import hashlib
import json
import zipfile

report = Path('D:/vivado_project/H7_KU5P/_report/bitstream_pcie_led_20261124')
output = report / 'output'
project = report.parent.parent
name = 'H7_DAS_pcie_led_20261124_spi4'
info = json.loads((output / 'build_info.json').read_text(encoding='utf-8'))
assert info['status'].startswith('PASS:'), 'Release verification has not passed'


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


readme = (report / 'BOARD_TEST_README.txt').read_text(encoding='utf-8-sig')
readme += '\n八、压缩包与实现日志说明\n'
readme += ('解压后，在 output 目录中选择本版 BIT、LTX、BIN 和 PRM。\n'
           '压缩包保留时序、CDC、DRC 和全局时钟连通性报告；不包含较大的 routed DCP。\n'
           'routed DCP 保留在原生成电脑的 output 目录，其校验值仍记录在 build_info.json。\n'
           '增量布线开始时出现 Route 35-4475，涉及 3 条时钟的参考引导树；该日志提示没有被屏蔽。\n'
           '最终全设计布线、全局时钟网连通性和 setup/hold 检查均通过，详见配套报告。\n')
(output / 'BOARD_TEST_README.txt').write_text(readme, encoding='utf-8-sig')

paths = [output / entry['name'] for entry in info['files'] if not entry['name'].endswith('.dcp')]
for entry in info['files']:
    if not entry['name'].endswith('.dcp'):
        assert sha(output / entry['name']) == entry['sha256'], entry['name']
paths += [output / 'build_info.json', output / 'BOARD_TEST_README.txt']
paths += [report / item for item in (
    'post_route_timing.rpt', 'post_route_drc.rpt', 'post_route_cdc.rpt',
    'post_route_methodology.rpt', 'post_route_check_timing.rpt', 'post_route_io.rpt', 'post_route_clocks.rpt',
    'post_route_bus_skew.rpt', 'post_route_clock_net_audit.txt', 'post_route_clock_routes.rpt',
    'FLASH_SPIX4.xdc', 'source_identity.json', 'source_commit.txt')]
assert all(path.is_file() for path in paths)
checksums = ''.join(f'{sha(path)}  {path.relative_to(report).as_posix()}\n' for path in paths)
checksum_path = report / 'DOWNLOAD_SHA256SUMS.txt'
checksum_path.write_text(checksums, encoding='ascii')
paths.append(checksum_path)
archive = output / (name + '_board_files.zip')
with zipfile.ZipFile(archive, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as bundle:
    for path in paths:
        bundle.write(path, path.relative_to(report).as_posix())
with zipfile.ZipFile(archive) as bundle:
    assert bundle.testzip() is None
    for path in paths:
        assert hashlib.sha256(bundle.read(path.relative_to(report).as_posix())).hexdigest() == sha(path)
(output / 'PACKAGE_SHA256.txt').write_text(f'{sha(archive)}  {archive.name}\n', encoding='ascii')

timing = info['timing']
record = f'''PCIe LED / 原始 ADC 可选 / SPI x4 构建记录

源码提交：{info['source_commit']}
源工程：D:/vivado_project/H7_KU5P/project_1.xpr
隔离构建目录：D:/vbuild/H7_20261124_led
输出目录：{output.as_posix()}
上板包：{archive.name}
包 SHA-256：{sha(archive)}
目标器件：{info['part']}；Vivado 2026.1。

本版包含默认 CHA 幅相窗口采集、可选 16 位紧密存储的原始 CHA 数据、PCIe link/PERST 状态灯。
Flash 为 MT25QU256ABA1EW9-0SIT，32 MiB，SPIx4，起始地址 0x00000000。
SPI_BUSWIDTH=4、CONFIG_MODE=SPIx4、CONFIGRATE=31.9 MHz、SPI_FALL_EDGE=YES、COMPRESS=TRUE。
Flash 属性由本次隔离构建的 FLASH_SPIX4.xdc 提供，未改动源工程 XPR；副本保存在本目录。

实际验证：
- 完整顶层/IP 综合、实现、BIT/LTX 导出和 BIN 转换完成。
- WNS={timing['wns_ns']} ns；WHS={timing['whs_ns']} ns；WPWS={timing['wpws_ns']} ns。
- setup、hold、脉宽失败端点均为 0；总线偏斜无违例。
- 最终 CDC Critical 为 0；DRC 无 Error/Critical Warning，无 DCIRST-1。
- 全设计 Fully Routed，{info['clock_routes_verified']} 条全局时钟网状态通过核对。
- 运行日志保留 Route 35-4475 的 3 条参考引导树提示，最终实际连通性与时序已单独验证。
- LTX 核名称/UUID 与 routed design 匹配；BIN 与 BIT 去头配置内容逐字节一致。
- {info['source_files_verified']} 个源文件、源 XPR、旧版 BIT 的身份/哈希均保持。
- 压缩包完成 CRC 和全部成员 SHA-256 读回核对。

验证边界：
SYSREF 板端相位/输入延迟、ADC SYNC 外部输出时序仍待确认；SPI 板级偏差仍为设计预算。
通用 RTL 严格风格门禁未全部通过，本次未改动 RTL。
未下载硬件，未实测 PCIe 枚举、DMA、DDR、Flash 烧写或掉电启动。
详细文件校验值及检查统计见同名 JSON 和输出目录中的 build_info.json。
'''
verification = project / 'verification'
(verification / 'PCIE_LED_SPI4_BUILD_20261124.txt').write_text(record, encoding='utf-8-sig')
(verification / 'PCIE_LED_SPI4_BUILD_20261124.json').write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding='utf-8')
(verification / 'FLASH_SPIX4_20261124.xdc').write_bytes((report / 'FLASH_SPIX4.xdc').read_bytes())
print(json.dumps({'archive': str(archive), 'bytes': archive.stat().st_size, 'sha256': sha(archive), 'members_verified': len(paths)}, indent=2))
