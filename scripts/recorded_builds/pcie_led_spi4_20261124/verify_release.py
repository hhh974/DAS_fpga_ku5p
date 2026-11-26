"""核对同一次实现的 BIT/LTX/SPIx4 BIN，写入可追溯发布清单。"""
from pathlib import Path
import hashlib
import json
import re

report = Path(__file__).resolve().parent
output = report / 'output'
name = 'H7_DAS_pcie_led_20261124_spi4'
project = Path('D:/vivado_project/H7_KU5P')
build = Path('D:/vbuild/H7_20261124_led')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return path.read_text(encoding='utf-8-sig', errors='replace')


assert (output / 'BUILD_COMPLETE.ok').is_file(), 'Vivado export incomplete'
timing = read(report / 'post_route_timing.rpt')
match = re.search(r'WNS\(ns\).*?\n.*?\n([^\n]+)', timing)
assert match, 'Missing timing summary'
values = match.group(1).split()
assert len(values) == 12, values
metrics = dict(zip(('wns_ns', 'tns_ns', 'setup_failing', 'setup_total',
                    'whs_ns', 'ths_ns', 'hold_failing', 'hold_total',
                    'wpws_ns', 'tpws_ns', 'pulse_failing', 'pulse_total'), map(float, values)))
assert all(metrics[key] >= 0 for key in ('wns_ns', 'whs_ns', 'wpws_ns')), metrics
assert all(metrics[key] == 0 for key in ('setup_failing', 'hold_failing', 'pulse_failing')), metrics
assert 'All user specified timing constraints are met.' in timing
cdc_text = read(report / 'post_route_cdc.rpt')
cdc = [dict(rule=m[0], severity=m[1], count=int(m[2])) for m in
       re.findall(r'^(CDC-\d+)\s+(Info|Warning|Critical)\s+(\d+)\s', cdc_text, re.M)]
assert cdc and not any(row['severity'] == 'Critical' and row['count'] for row in cdc)
drc = read(report / 'post_route_drc.rpt')
assert 'Fully Routed' in drc and 'DCIRST-1' not in drc
assert not re.search(r'\|\s*(Error|Critical Warning)\s*\|', drc)
assert 'VIOLATED' not in read(report / 'post_route_bus_skew.rpt')
clock_routes = read(report / 'post_route_clock_net_audit.txt').splitlines()
assert clock_routes and all(line.rsplit('=', 1)[1] in ('ROUTED', 'INTRASITE', 'NOLOADS') for line in clock_routes)
implementation_log = read(build / 'project_1.runs/impl_1/runme.log')
implementation_critical_ids = re.findall(r'^CRITICAL WARNING: \[([^\]]+)\]', implementation_log, re.M)
assert all(item == 'Route 35-4475' for item in implementation_critical_ids), implementation_critical_ids
clock_guidance_counts = re.findall(r'^CRITICAL WARNING: \[Route 35-4475\] (\d+) global clock net', implementation_log, re.M)

bit_path = output / (name + '.bit')
ltx_path = output / (name + '.ltx')
bin_path = output / (name + '_mt25qu256.bin')
prm_path = bin_path.with_suffix('.prm')
files = [bit_path, ltx_path, bin_path, prm_path, output / (name + '_routed.dcp')]
assert all(path.is_file() and path.stat().st_size > 0 for path in files)

# LTX 中的核名称与 UUID 必须与实际 routed design 导出的清单一致。
ltx = json.loads(read(ltx_path))
cores = {core['name']: core for group in ltx['ltx_root']['ltx_data'] for core in group.get('debug_cores', [])}
expected = {}
for block in read(output / 'debug_cores.txt').split('CORE=')[1:]:
    lines = block.splitlines()
    expected[lines[0]] = dict(line.split('=', 1) for line in lines[1:] if '=' in line)
assert set(cores) == set(expected), (list(cores), list(expected))
for core_name, props in expected.items():
    if props.get('UUID', '').strip('0'):
        assert cores[core_name]['uuid'].lower() == props['UUID'].lower(), core_name
assert cores['ila_data']['type'] == cores['u_ila_ddr4']['type'] == 'ILA_V3'

# BIT 是带 a/b/c/d/e 标签头的配置数据；BIN 应与去头后的完整数据逐字节一致。
blob = bit_path.read_bytes()
offset = 2 + int.from_bytes(blob[:2], 'big')
assert int.from_bytes(blob[offset:offset+2], 'big') == 1, 'Invalid BIT header'
offset += 2
header = {}
while True:
    key = chr(blob[offset])
    offset += 1
    length_bytes = 4 if key == 'e' else 2
    length = int.from_bytes(blob[offset:offset+length_bytes], 'big')
    offset += length_bytes
    if key == 'e':
        payload = blob[offset:offset+length]
        assert offset + length == len(blob), 'BIT payload length mismatch'
        break
    assert key in 'abcd', key
    header[key] = blob[offset:offset+length].rstrip(b'\0').decode('ascii')
    offset += length
assert header['b'] == 'xcku5p-ffvb676-2-i', header
binary = bin_path.read_bytes()
assert binary == payload, 'SPIx4 BIN differs from BIT configuration payload'
assert 0 < len(binary) <= 32 * 1024 * 1024
properties = read(output / 'design_properties.txt')
assert 'BITSTREAM.CONFIG.SPI_BUSWIDTH=4' in properties
assert 'CONFIG_MODE=SPIx4' in properties
assert 'BITSTREAM.CONFIG.CONFIGRATE=31.9' in properties
prm = read(prm_path)
assert bit_path.name in prm and re.search(r'0x0{8}', prm, re.I), prm
assert re.search(r'Interface\s+SPIX4\b', prm, re.I), 'PRM does not describe SPIx4'

identities = json.loads(read(report / 'source_identity.json'))
source_changes = []
for item in identities:
    relative = item['path']
    assert sha(project / relative) == item['sha256'], 'Active source changed: ' + relative
    built_sha = sha(build / relative)
    if built_sha != item['sha256']:
        source_changes.append({'path': relative, 'snapshot_sha256': item['sha256'], 'built_sha256': built_sha})
assert not source_changes, source_changes
assert sha(project / 'project_1.xpr') == sha(report / 'original_project_1.xpr'), 'Active XPR modified'
old_bit = project / '_report/cdc_dci_20261123/output/H7_DAS_window_cdc_dci_20261123.bit'
assert sha(old_bit) == 'af98e3b265fe47f96d310d0d3ef8de2b40fedc4af9fe79187630e51343f20f42'
assert sha(bit_path) != sha(old_bit), 'Unexpected old bitstream reused'

manifest = {
    'status': 'PASS: routed timing/DRC/CDC, matching LTX UUIDs and byte-identical SPIx4 BIN payload',
    'name': name, 'source_commit': read(report / 'source_commit.txt').strip(),
    'project': str(project), 'isolated_build': str(build), 'vivado': '2026.1',
    'part': header['b'], 'bit_header': header, 'timing': metrics, 'cdc': cdc,
    'source_files_verified': len(identities), 'clock_routes_verified': len(clock_routes),
    'implementation_critical_messages': implementation_critical_ids,
    'clock_guidance_at_route_start': {
        'incomplete_reference_guidance_net_counts': list(map(int, clock_guidance_counts)),
        'final_global_clock_route_audit': 'PASS',
        'audit_file': '../post_route_clock_net_audit.txt',
        'note': 'Route-start reference guidance warning is retained in the log; actual final global clock connectivity is separately verified.',
    },
    'source_xpr_sha256': sha(report / 'original_project_1.xpr'),
    'source_manifest_sha256': sha(report / 'source_identity.json'),
    'configuration_xdc_sha256': sha(report / 'FLASH_SPIX4.xdc'),
    'build_scripts': [{'name': item, 'sha256': sha(report/item)} for item in
                      ('build_latest.tcl', 'export_latest.tcl', 'post_synth_audit.tcl',
                       'audit_linked_io.tcl', 'impl_limits.tcl', 'verify_release.py')],
    'flash': {'part': 'mt25qu256-spi-x1_x2_x4', 'model': 'MT25QU256ABA1EW9-0SIT',
              'interface': 'SPIx4', 'capacity_bytes': 32*1024*1024, 'start_address': '0x00000000',
              'last_address': hex(len(binary)-1), 'configrate_mhz': 31.9, 'compress': True},
    'bit_payload_offset': offset, 'bin_payload_byte_identical': True,
    'debug_cores': [{'name': k, 'type': v['type'], 'uuid': v.get('uuid')} for k, v in cores.items()],
    'files': [{'name': path.name, 'bytes': path.stat().st_size, 'sha256': sha(path)} for path in files],
    'source_modified': False, 'hardware_verified': False,
    'known_limits': ['SYSREF input phase/input-delay remains pending user measurement',
                     'ADC SYNC external output timing remains pending confirmation',
                     'SPI board-skew allowance remains a design budget, not measured',
                     'Native strict RTL style gates have not all passed',
                     'PCIe enumeration, DMA, DDR and Flash startup need hardware verification'],
}
(output/'build_info.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding='utf-8')
(output/'SHA256SUMS.txt').write_text(''.join(f"{item['sha256']}  {item['name']}\n" for item in manifest['files']), encoding='ascii')
print(json.dumps({'status': manifest['status'], 'timing': metrics, 'flash': manifest['flash'], 'files': manifest['files']}, indent=2))
