"""核对同一次实现的 BIT/LTX/SPIx4 BIN，写入可追溯发布清单。"""
from pathlib import Path
import hashlib
import json
import re
import subprocess
import sys

report = Path(__file__).resolve().parent
output = report / 'output'
name = 'H7_DAS_125M_20261203_spi4'
project = Path('D:/vivado_project/H7_KU5P')
build = Path('D:/vbuild/H7_20261203_cdc')
staged_validation = '--staged-source' in sys.argv
source_tree = report / 'stage' if staged_validation else project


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
coverage_text = read(report / 'post_route_check_timing.rpt')
coverage = {name: int(count) for name, count in
            re.findall(r'^\d+\. checking ([a-z_]+) \((\d+)\)', coverage_text, re.M)}
for coverage_field in ('no_clock', 'constant_clock', 'pulse_width_clock',
             'unconstrained_internal_endpoints', 'multiple_clock',
             'generated_clocks', 'loops', 'partial_input_delay',
             'partial_output_delay', 'latch_loops'):
    assert coverage.get(coverage_field) == 0, (coverage_field, coverage.get(coverage_field))
cdc_text = read(report / 'post_route_cdc.rpt')
cdc = [dict(rule=m[0], severity=m[1], count=int(m[2])) for m in
       re.findall(r'^(CDC-\d+)\s+(Info|Warning|Critical)\s+(\d+)\s', cdc_text, re.M)]
assert cdc and not any(row['severity'] == 'Critical' and row['count'] for row in cdc)
jesd_read = read(report / 'linked_jesd_read_control.txt')
jesd_read_drivers = [line for line in jesd_read.splitlines() if line.startswith('PIN=')]
assert 'ARVALID_PIN_COUNT=1' in jesd_read and jesd_read_drivers
assert all(line.endswith('REF=GND') for line in jesd_read_drivers), jesd_read_drivers
drc = read(report / 'post_route_drc.rpt')
assert 'Fully Routed' in drc and 'DCIRST-1' not in drc
assert not re.search(r'\|\s*(Error|Critical Warning)\s*\|', drc)
bus_skew_text = read(report / 'post_route_bus_skew.rpt')
assert 'VIOLATED' not in bus_skew_text
bus_skew_slacks = [float(value) for value in re.findall(r'Slack \(MET\)\s*:\s*(-?[0-9.]+)ns', bus_skew_text)]
assert bus_skew_slacks and min(bus_skew_slacks) >= 0.0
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

# 上板说明使用固定的探针布局，除 UUID 外还核对最终 LTX 的实际连线。
adc_names = ('cha_sample0', 'cha_sample1', 'chb_sample0', 'chb_sample1',
             'chc_sample0', 'chc_sample1', 'chd_sample0', 'chd_sample1',
             'cha_i0', 'cha_i1', 'cha_q0', 'cha_q1', 'cha_iq_valid',
             'cha_magnitude0', 'cha_phase0', 'cha_magnitude1', 'cha_phase1',
             'cha_polar_valid')
probe_contract = {
    'ila_data': [(index, 0, 13 if index < 8 else (0 if index in (12, 17) else 15), net)
                 for index, net in enumerate(adc_names)],
    'u_ila_ddr4': [
        (0, 0, 1, 'st_writer_state'), (0, 2, 2, 'fdma_wbusy'),
        (0, 3, 3, 'fdma_wready'), (0, 4, 4, 'fdma_wvalid'),
        (0, 5, 5, 'fdma_wareq'), (0, 6, 6, 'st_write_timeout'),
        (0, 7, 7, 'st_sample_gap'), (0, 8, 8, 'st_fifo_overflow'),
        (0, 9, 9, 'st_capture_active'), (0, 10, 10, 'ui_rstn'),
        (0, 11, 11, 'ddr4_calib'), (0, 12, 12, 'mailbox_write_timeout'),
        (0, 13, 13, 'mailbox_read_timeout'), (0, 14, 14, 'ack_error'),
        (0, 15, 15, 'st_ring_full'), (1, 0, 15, 'fdma_wsize'),
        (1, 16, 47, 'fdma_waddr'), (1, 48, 79, 'fdma_wdata'),
        (2, 0, 31, 'st_frame_wr_cnt'), (2, 32, 47, 'clk_ratio')],
}
for core_name, contract in probe_contract.items():
    actual = [(pin['portIndex'], pin['leftIndex'], pin['rightIndex'], net['name'])
              for pin in cores[core_name]['pins'] for net in pin.get('nets', [])]
    assert sorted(actual) == sorted(contract), (core_name, actual)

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
assert 'CFGBVS=GND' in properties and 'CONFIG_VOLTAGE=1.8' in properties
assert 'BITSTREAM.GENERAL.COMPRESS=1' in properties or 'BITSTREAM.GENERAL.COMPRESS=TRUE' in properties
assert 'BITSTREAM.CONFIG.SPI_FALL_EDGE=YES' in properties
if len(binary) > 16 * 1024 * 1024:
    assert 'BITSTREAM.CONFIG.SPI_32BIT_ADDR=YES' in properties, 'Image exceeds 24-bit Flash addressing'
prm = read(prm_path)
assert bit_path.name in prm and re.search(r'0x0{8}', prm, re.I), prm
assert re.search(r'Interface\s+SPIX4\b', prm, re.I), 'PRM does not describe SPIx4'

identities = json.loads(read(report / 'source_identity.json'))
source_changes = []
for item in identities:
    relative = item['path']
    if relative == 'project_1.xpr':
        continue  # 隔离XPR由Vivado更新，活动XPR在下面独立核验。
    assert sha(source_tree / relative) == item['sha256'], 'Source differs from validated snapshot: ' + relative
    built_sha = sha(build / relative)
    if built_sha != item['sha256']:
        source_changes.append({'path': relative, 'snapshot_sha256': item['sha256'], 'built_sha256': built_sha})
assert not source_changes, source_changes
assert sha(source_tree / 'project_1.xpr') == sha(report / 'original_project_1.xpr'), 'Source XPR differs from input snapshot'
old_bit = project / '_report/cdc_dci_20261123/output/H7_DAS_window_cdc_dci_20261123.bit'
assert sha(old_bit) == 'af98e3b265fe47f96d310d0d3ef8de2b40fedc4af9fe79187630e51343f20f42'
assert sha(bit_path) != sha(old_bit), 'Unexpected old bitstream reused'
reset_source = read(report / 'synth_capture_reset.txt')
assert 'capture_release_adc_reg' in reset_source and 'REF=FD' in reset_source
repair = json.loads(read(report / 'repair_validation.json'))
assert repair['status'].startswith('PASS') and len(repair['simulations']) == 3
source_commit = None if staged_validation else read(report / 'source_commit.txt').strip()
if not staged_validation:
    assert re.fullmatch(r'[0-9a-f]{40}', source_commit or ''), 'Validated source commit is pending'
    assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=project).decode().strip() == source_commit

manifest = {
    'status': 'PASS: routed timing/DRC/CDC, matching LTX UUIDs and byte-identical SPIx4 BIN payload',
    'name': name, 'source_commit': source_commit,
    'source_base_commit': read(report / 'source_base_commit.txt').strip(),
    'publication_ready': not staged_validation,
    'source_snapshot_state': 'staged repair validated before promotion' if staged_validation else 'validated repair promoted and committed',
    'project': str(project), 'isolated_build': str(build), 'vivado': '2026.1',
    'part': header['b'], 'bit_header': header, 'timing': metrics,
    'timing_coverage': coverage, 'cdc': cdc,
    'bus_skew': {'reported_paths_checked': len(bus_skew_slacks), 'minimum_slack_ns': min(bus_skew_slacks)},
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
                       'audit_linked_io.tcl', 'audit_jesd_read.tcl', 'impl_limits.tcl', 'verify_release.py')],
    'flash': {'part': 'mt25qu256-spi-x1_x2_x4', 'model': 'MT25QU256ABA1EW9-0SIT',
              'interface': 'SPIx4', 'capacity_bytes': 32*1024*1024, 'start_address': '0x00000000',
              'last_address': hex(len(binary)-1), 'configrate_mhz': 31.9, 'compress': True},
    'bit_payload_offset': offset, 'bin_payload_byte_identical': True,
    'debug_cores': [{'name': k, 'type': v['type'], 'uuid': v.get('uuid')} for k, v in cores.items()],
    'debug_probe_layout_verified': {name: len(pins) for name, pins in probe_contract.items()},
    'files': [{'name': path.name, 'bytes': path.stat().st_size, 'sha256': sha(path)} for path in files],
    'source_matches_snapshot': True, 'source_rtl_changed_for_build': True, 'hardware_verified': False,
    'repair': repair,
    'session_interface_version': 2, 'polar_status_version': 6, 'raw_status_version': 5,
    'polar_sample_rate_hz': 125000000, 'raw_sample_rate_hz': 500000000,
    'default_window_source_samples': 5000, 'source_sample_rate_hz': 500000000,
    'known_limits': ['SYSREF input phase/input-delay remains pending user measurement',
                     'ADC SYNC external output timing remains pending confirmation',
                     'MIG-managed DDR RESET_n has no generic output-delay constraint; startup/calibration require hardware checks',
                     'SPI board-skew allowance remains a design budget, not measured',
                     'Native strict RTL style gates have not all passed',
                     'PCIe enumeration, DMA, DDR and Flash startup need hardware verification'],
}
(output/'build_info.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding='utf-8')
(output/'SHA256SUMS.txt').write_text(''.join(f"{item['sha256']}  {item['name']}\n" for item in manifest['files']), encoding='ascii')
print(json.dumps({'status': manifest['status'], 'timing': metrics, 'flash': manifest['flash'], 'files': manifest['files']}, indent=2))
