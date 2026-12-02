"""仅在文件/实现验证通过后打包，逐成员校验ZIP并记录补充回归与主机版本。"""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZIP_DEFLATED
import json
import shutil
import subprocess
import sys

report = Path(__file__).resolve().parent
output = report / 'output'
subprocess.run([sys.executable, '-X', 'utf8', str(report / 'verify_release.py')], check=True)
info = json.loads((output / 'build_info.json').read_text(encoding='utf8'))
assert info['publication_ready'] is True, 'Do not publish an uncommitted staged repair'
review = json.loads((report / 'review_findings.json').read_text(encoding='utf8'))
assert review['final_review_complete'] is True and review['source_commit'] == info['source_commit']
regressions = []
for parent, provenance in [(report.parent / 'b4/reg', 'unchanged module regression before reset repair'),
                           (report.parent / 'b4/ten_km_verified', 'unchanged window data path before reset repair'),
                           (report / 'sim', 'repaired reset and real-FIFO integration')]:
    for directory in sorted(parent.iterdir()):
        if not directory.is_dir():
            continue
        log = directory / 'simulate.log'
        text = log.read_text(encoding='utf8', errors='replace')
        assert 'PASS' in text and not any(mark in text for mark in ['Fatal:', 'ERROR:', 'FAIL', 'TIMEOUT']), log
        regressions.append({'scenario':str(directory.relative_to(report.parent)).replace('\\', '/'),
                            'scope': provenance,
                            'result':next(line for line in text.splitlines() if 'PASS' in line),
                            'log_sha256':sha256(log.read_bytes()).hexdigest()})
assert len(regressions) == 12
ports = json.loads((report / 'register_ip_port_audit.json').read_text())
assert ports['status'] == 'PASS'
host = json.loads((report / 'host_runtime_audit.json').read_text(encoding='utf8'))
for entry in host['files']:
    path = output / 'host_capture_control' / entry['path']
    assert sha256(path.read_bytes()).hexdigest() == entry['sha256'], path
info['supplemental_simulations'] = regressions
info['session_register_ip_audit'] = ports
info['fir_numerical_audit'] = json.loads((report / 'fir_frequency_audit.json').read_text())
info['jesd_width_static_audit'] = json.loads((report / 'jesd_width_audit.json').read_text())
info['host_package'] = {'source_commit':host['source_commit'],
                        'tested_host_source_commit':host['tested_host_source_commit'],
                        'source_files_verified':len(host['source_files_verified']), 'tests':host['tests'],
                        'dependency_scan':host['dependency_scan'], 'binaries':len(host['files'])}
info['source_rtl_changed_for_build'] = True
info['native_gate_boundary'] = 'Strict native style gates remain failed; external implementation evidence is reported separately.'
(output / 'build_info.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
# 将真正用于放行的报告随包保留，避免只有结论而缺少可复查的依据。
evidence = output / 'verification'
evidence.mkdir(exist_ok=True)
for filename in (
        'post_route_timing.rpt', 'post_route_cdc.rpt', 'post_route_drc.rpt',
        'post_route_bus_skew.rpt', 'post_route_status.rpt',
        'post_route_clock_net_audit.txt', 'post_route_check_timing.rpt',
        'post_route_methodology.rpt', 'post_route_clocks.rpt', 'post_route_io.rpt',
        'linked_spi_audit.txt', 'linked_spi_timing.rpt', 'linked_cdc.rpt',
        'register_ip_port_audit.json', 'host_runtime_audit.json',
        'fir_frequency_audit.json', 'jesd_width_audit.json', 'linked_jesd_read_control.txt', 'validation_preflight.json',
        'review_findings.json', 'source_identity.json', 'source_commit.txt',
        'source_base_commit.txt', 'source_changes.json', 'repair_validation.json',
        'reset_cdc_0.rpt', 'reset_cdc_1.rpt', 'synth_capture_reset.txt', 'linked_cdc_review.json'):
    shutil.copy2(report / filename, evidence / filename)
for entry in regressions:
    source = report.parent / entry['scenario'] / 'simulate.log'
    destination = evidence / 'simulations' / entry['scenario'] / 'simulate.log'
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)
    # 10 km 补充测试使用临时修改的激励，随日志保存其实际内容和模式输入。
    for stimulus_name in ('tb_window_config.v', 'tb_window_capture.v', 'window_test_mode.mem'):
        stimulus = source.parent / stimulus_name
        if stimulus.is_file():
            shutil.copy2(stimulus, destination.parent / stimulus_name)
# 校验清单覆盖实际交付目录；它自身不进入递归校验列表。
files = sorted(p for p in output.rglob('*') if p.is_file() and p.name != 'SHA256SUMS.txt')
members = [{'path':str(p.relative_to(output)).replace('\\','/'),
            'bytes':p.stat().st_size, 'sha256':sha256(p.read_bytes()).hexdigest()} for p in files]
(output / 'SHA256SUMS.txt').write_text(''.join(f"{item['sha256']}  {item['path']}\n" for item in members),encoding='utf8')
archive = report / 'H7_DAS_125M_20261203_spi4_board_files.zip'
assert not archive.exists(), f'Refuse to overwrite release archive: {archive}'
files.append(output / 'SHA256SUMS.txt')
with ZipFile(archive, 'x', compression=ZIP_DEFLATED, compresslevel=6) as z:
    for file in files:
        z.write(file, str(file.relative_to(output)).replace('\\','/'))
with ZipFile(archive) as z:
    assert z.testzip() is None
    for item in members:
        assert sha256(z.read(item['path'])).hexdigest() == item['sha256'], item['path']
manifest = {'name':'polar_125m_spi4_20261203', 'source_commit':info['source_commit'],
            'status':info['status'], 'timing':info['timing'], 'flash':info['flash'],
            'hardware_verified':False, 'source_rtl_changed_for_build':True,
            'files':members, 'archive':{'name':archive.name,'bytes':archive.stat().st_size,
                                      'sha256':sha256(archive.read_bytes()).hexdigest(),
                                      'members_verified':len(files)}}
(report / 'release_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print(json.dumps({'status':'PASS archive CRC and all member SHA-256 checks',
                  'archive':manifest['archive'],'supplemental_simulations':len(regressions)},indent=2))
