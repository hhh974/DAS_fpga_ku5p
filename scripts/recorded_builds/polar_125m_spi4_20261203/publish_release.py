"""发布已通过校验的本机文件和构建记录；不重跑构建、不覆盖历史发布。"""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZIP_DEFLATED
import json
import shutil
import subprocess

root = Path('D:/vivado_project/H7_KU5P')
report = root / '_report/b5'
output = report / 'output'
release = root / 'releases/polar_125m_spi4_20261203'
snapshot = root / 'scripts/recorded_builds/polar_125m_spi4_20261203'
info = json.loads((output / 'build_info.json').read_text(encoding='utf8'))
manifest = json.loads((report / 'release_manifest.json').read_text(encoding='utf8'))
assert info['status'].startswith('PASS:') and manifest['status'] == info['status']
assert info['publication_ready'] is True
assert not info['hardware_verified']
assert not release.exists() and not snapshot.exists(), 'Refuse to overwrite a published release'
assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root).decode().strip() == info['source_commit']
assert not subprocess.check_output(['git', 'diff', '--name-only'], cwd=root).strip()
assert not subprocess.check_output(['git', 'diff', '--cached', '--name-only'], cwd=root).strip()

def digest(path):
    return sha256(path.read_bytes()).hexdigest()

for item in manifest['files']:
    assert digest(output / item['path']) == item['sha256'], item['path']
archive = report / manifest['archive']['name']
assert digest(archive) == manifest['archive']['sha256']

# 文档更新前保留原件；硬件源码快照已经由 prepare_build.py 单独保存。
with ZipFile(report / 'documentation_prepublication.zip', 'x', compression=ZIP_DEFLATED) as backup:
    for relative in ('README.md', 'releases/README.md', 'scripts/README.md',
                     'uisrc/06_ddr4_capture/README.md', 'docs/SESSION_PROTOCOL_20261202.md'):
        backup.write(root / relative, relative)

artifacts = release / 'artifacts'
artifacts.mkdir(parents=True)
shutil.copytree(output, artifacts / 'output')
shutil.copy2(archive, artifacts / archive.name)
for item in manifest['files']:
    assert digest(artifacts / 'output' / item['path']) == item['sha256'], item['path']
assert digest(artifacts / archive.name) == manifest['archive']['sha256']
manifest['published_output'] = 'releases/polar_125m_spi4_20261203/artifacts/output'
manifest['published_archive'] = 'releases/polar_125m_spi4_20261203/artifacts/' + archive.name
(release / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
shutil.copy2(output / 'SHA256SUMS.txt', release / 'SHA256SUMS.txt')

snapshot.mkdir(parents=True)
provenance = []
names = ('prepare_build.py', 'build_latest.tcl', 'post_synth_audit.tcl',
         'impl_limits.tcl', 'audit_linked_io.tcl', 'audit_jesd_read.tcl', 'export_latest.tcl',
         'verify_release.py', 'verify_published.py', 'package_release.py', 'publish_release.py', 'write_build_record.py',
         'package_host.py', 'audit_register_ip.py', 'audit_fir_inputs.py', 'check_10km.py',
         'promote_sources.py', 'record_source_commit.py',
         'update_project_docs.py', 'finalize_review.py',
         'audit_jesd_width.py', 'jesd_width_audit.json', 'FLASH_SPIX4.xdc',
         'reset_copied_run_state.ps1', 'run_state_moves.json',
         'check_reset_cdc.tcl', 'reset_cdc_probe.v', 'repair_validation.json',
         'source_base_commit.txt', 'source_changes.json', 'source_promotion.json', 'staged_build_info.json',
         'synthesis_warning_delta.json', 'linked_cdc_review.json',
         'source_commit.txt', 'source_identity.json', 'validation_preflight.json',
         'register_ip_port_audit.json', 'fir_frequency_audit.json',
         'host_runtime_audit.json', 'review_findings.json')
for name in names + ('BOARD_TEST_README.txt',):
    if name == 'BOARD_TEST_README.txt':
        source = output / name
    elif name == 'check_10km.py':
        source = report.parent / 'b4' / name
    else:
        source = report / name
    shutil.copy2(source, snapshot / name)
    assert digest(source) == digest(snapshot / name)
    provenance.append({'name': name, 'source': str(source), 'bytes': source.stat().st_size,
                       'sha256': digest(source)})
(snapshot / 'provenance.json').write_text(json.dumps(provenance, ensure_ascii=False, indent=2)+'\n', encoding='utf8')

timing = info['timing']
release_readme = f'''# 125 MS/s 幅相 / 会话接口 2 / SPI x4

功能源码提交：`{info['source_commit']}`；器件 `xcku5p-ffvb676-2-i`，Vivado 2026.1。任务开始于 2026-12-02；本版加入会话 INIT/FIFO 复位 CDC 修复后于 2026-12-03 重建，BIT 头实际生成时间为 `{info['bit_header']['c']} {info['bit_header']['d']}`。

## 上板文件

[完整上板包](artifacts/{archive.name}) 包含同次实现的 BIT、LTX、SPIx4 BIN、PRM、routed DCP、新 Qt 上位机及运行库、检查报告和上板说明。解压后文件直接位于包根目录；保留整个 `host_capture_control` 文件夹。

- [BIT](artifacts/output/H7_DAS_125M_20261203_spi4.bit)
- [LTX](artifacts/output/H7_DAS_125M_20261203_spi4.ltx)
- [SPIx4 BIN](artifacts/output/H7_DAS_125M_20261203_spi4_mt25qu256.bin)
- [上板说明](artifacts/output/BOARD_TEST_README.txt)
- [配套上位机](artifacts/output/host_capture_control/capture_control.exe)

Flash 为 MT25QU256ABA1EW9-0SIT / `mt25qu256-spi-x1_x2_x4`，容量 32 MiB，SPIx4，起始地址 0x00000000，配置频率 31.9 MHz。先通过 JTAG 验证功能，再执行 Flash Program/Verify 和掉电启动检查。本轮未操作硬件。

幅相 CAP1 版本 6、RAW 版本 5、会话快照接口 2。旧 BIT、旧上位机不能混用。约 10 km 窗口设源点数 50000，即约 100 μs、幅相输出 12500 点；默认仍为 5000 源点/10 μs。

## 结果与证据

完整综合/实现已通过；WNS `{timing['wns_ns']:+.3f} ns`，WHS `{timing['whs_ns']:+.3f} ns`，WPWS `{timing['wpws_ns']:+.3f} ns`。setup/hold/pulse 失败端点均为 0，无未约束的内部端点；DRC 无 Error/Critical，CDC 无 Critical，总线偏斜通过。LTX UUID、探针布局和 BIT/BIN 配置负载逐字节匹配。

上板前检查发现并修复 INIT 与基础复位组合后跨入 FIFO 的 CDC-10。复位改由 ADC 域单一寄存器驱动，基础复位仍可异步拉低，释放/INIT 响应在 ADC 边沿更新；正常采样流水线不变。真实 FIFO 对比从 1 项 Critical 降到 0，修复后 3 个 xsim 场景通过，包含复位边界和完整会话集成。

另有本任务修复前 9 个场景覆盖未改动的基础模块和 10 km 数据路径。此前的 13 个场景和 Qt 52 项回归见[功能验证](../../verification/POLAR_DECIMATION_VALIDATION_20261202.md)，其证据未冒充修复后的全量仿真。主机源码逐字节一致。原生严格风格门禁未全部通过；板外时序、实际光学/PCIe/DDR/DMA 性能与 Flash 启动仍需上板确认。

- [完整构建记录](../../verification/POLAR_125M_SPI4_BUILD_20261203.md)
- [发布清单](manifest.json)：所有成员的长度与 SHA-256。
- [成员校验表](SHA256SUMS.txt)：路径相对 `artifacts/output/` 或解压目录。
- [构建脚本快照](../../scripts/recorded_builds/polar_125m_spi4_20261203/README.md)

ZIP SHA-256：`{manifest['archive']['sha256']}`。ZIP CRC 和全部 {manifest['archive']['members_verified']} 个成员已回读校验，发布副本再次核对 SHA-256。

二进制与完整运行证据保存在本机 `artifacts/` 和 `_report/b5/`，未纳入 Git；仅克隆仓库不包含它们。两个副本均在同一磁盘，不构成独立备份。
'''
(release / 'README.md').write_text(release_readme, encoding='utf8')
(snapshot / 'README.md').write_text(f'''# 125 MS/s 幅相 / SPI x4 实际构建快照

本目录保存 `_report/b5/` 中实际使用的构建、检查、打包脚本和输入记录；来源路径、字节数及 SHA-256 见 [provenance.json](provenance.json)。功能源码为 `{info['source_commit']}`，基于 `f16161b` 修复 INIT/FIFO 复位 CDC。完整记录见 [构建验证](../../../verification/POLAR_125M_SPI4_BUILD_20261203.md)。

`prepare_build.py` 从修复暂存副本创建隔离工程，保留源码 ZIP/哈希，并复制同源 IP 输出。会话寄存器 IP 已在 b4 强制重建，b5 核对真实端口及 DCP 身份；`build_latest.tcl` 完成新的顶层综合和实现，旧 routed DCP 仅作物理参考。复制的中断顶层运行状态由 `reset_copied_run_state.ps1` 单独备份，未删除已完成的 IP 结果。`export_latest.tcl` 通过最终检查后从同一设计导出 BIT/LTX/BIN/DCP。

`verify_release.py --staged-source` 先检查时序、CDC/DRC、约束覆盖、SPI 属性、探针及负载身份；`promote_sources.py` 在基线哈希和 Git 状态守卫下备份并推广 11 个修复文件。功能提交后再次以活动源码验证，才由 `package_release.py` 核对回归、主机运行库及 ZIP，并由 `publish_release.py` 发布副本。脚本不会替代人工差异审阅或自行放宽物理检查。

本次新增复位单元测试与真实 FIFO 会话集成的入口为工程 `verification/run_session_checks.py`；`check_reset_cdc.tcl` 使用实际 FIFO IP 对比修复前后 CDC，明确检查无剩余黑盒。10 km 补充测试在 `_report/b4/check_10km.py` 中执行，此处保存其逐字节副本，发布包同时保留修改过的激励文件；对应数据通路未被本次复位修复改动。`package_host.py` 从此前通过测试的 Release 构建复制主机，核对 15 个对应源码与 DLL 依赖。原生风格门禁失败、缺少技能依赖和未渲染时序图单独记录。

## 原位置与前提

- Vivado：`E:/2026.1/Vivado`；隔离工程：`D:/vbuild/H7_20261203_cdc/project_1.xpr`。
- 原报告及脚本：`D:/vivado_project/H7_KU5P/_report/b5/`；功能源码和输出目录均写入脚本。
- 布线参考：`_report/bitstream_pcie_led_20261124/output/H7_DAS_pcie_led_20261124_spi4_routed.dcp`。
- 真实 FIFO 仿真网表来自 `D:/vbuild/H7_20261124_led/`，其有效 XCI 与当前工程逐字节一致。
- 主机 Release 源自 `_report/d4/stage/host/H7_CaptureControl/build-msvc64/release/`，另需本机 MSVC/Qt 运行库。

这些是实际运行快照，保留绝对路径与生成前提，不能直接从本目录执行，也不是从干净克隆开始的一键构建工具。校验器原本核对的是构建时活动源码；后续文档提交后直接重跑会因文档哈希变化而拒绝，需使用记录的源码提交/快照复现。完整日志、DCP、生成缓存、源码备份 ZIP 未纳入 Git。

本次对快照进行了逐字节哈希核对与 Python 语法检查；构建本身使用原报告目录中的脚本。没有下载 FPGA、编程 Flash 或执行上板测试。
''', encoding='utf8')
print(json.dumps({'status': 'PASS published copies and script provenance',
                  'release': str(release), 'snapshot_files':len(provenance)}, ensure_ascii=False))
