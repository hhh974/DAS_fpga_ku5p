"""从已验证的修复暂存副本建立隔离工程，复用同源 IP 输出，活动源码在完整验证前保持不变。"""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZIP_DEFLATED
import json
import re
import shutil
import subprocess

project = Path('D:/vivado_project/H7_KU5P')
report = project / '_report/b5'
stage = report / 'stage'
previous = Path('D:/vbuild/H7_20261202_d4')
build = Path('D:/vbuild/H7_20261203_cdc')
assert build.parent.resolve() == Path('D:/vbuild').resolve() and not build.exists()
assert not subprocess.check_output(['git', 'diff', '--name-only'], cwd=project).strip()
assert not subprocess.check_output(['git', 'diff', '--cached', '--name-only'], cwd=project).strip()
base_commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=project).decode().strip()
baseline = json.loads((project / '_report/b4/source_identity.json').read_text())
for item in baseline:
    assert sha256((project / item['path']).read_bytes()).hexdigest() == item['sha256'], item['path']
extra = ['uisrc/06_ddr4_capture/capture_adc_reset.v',
         'uisrc/06_ddr4_capture/capture_adc_reset_spec.md',
         'verification/tb_capture_adc_reset.v', 'verification/tb_capture_adc_reset_spec.md']
paths = [item['path'] for item in baseline] + extra
assert len(set(paths)) == len(paths)
assert shutil.disk_usage(build.parent).free > 10 * 1024**3
build.mkdir()
identities = []
with ZipFile(report / 'source_prebuild.zip', 'x', compression=ZIP_DEFLATED) as backup:
    for relative in paths:
        source = stage / relative
        destination = build / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)
        backup.write(source, relative)
        identities.append({'path': relative, 'sha256': sha256(source.read_bytes()).hexdigest()})
for directory in ['project_1.gen', 'project_1.runs', 'project_1.cache', 'project_1.ip_user_files']:
    source = previous / directory
    if source.is_dir():
        shutil.copytree(source, build / directory, dirs_exist_ok=True)
        print('COPIED same-source generated outputs', directory, flush=True)

# 保留 b4 中已完成 IP 的工程状态，源文件仍采用本次快照；仅增加新复位模块入口。
xpr = (previous / 'project_1.xpr').read_text(encoding='utf8')
xpr = re.sub(re.escape('D:/vbuild/H7_20261202_d4'), str(build).replace('\\', '/'), xpr, flags=re.I)
xpr = xpr.replace('_report/b4/', '_report/b5/')
anchor = '      <File Path="$PPRDIR/uisrc/06_ddr4_capture/capture_session_control.v">'
assert xpr.count(anchor) == 1
new_entry = '''      <File Path="$PPRDIR/uisrc/06_ddr4_capture/capture_adc_reset.v">
        <FileInfo>
          <Attr Name="UsedIn" Val="synthesis"/>
          <Attr Name="UsedIn" Val="implementation"/>
          <Attr Name="UsedIn" Val="simulation"/>
        </FileInfo>
      </File>
'''
xpr = xpr.replace(anchor, new_entry + anchor)
(build / 'project_1.xpr').write_text(xpr, encoding='utf8')
shutil.copy2(stage / 'project_1.xpr', report / 'original_project_1.xpr')
shutil.copy2(project / 'project_1.xpr', report / 'active_prechange_project_1.xpr')
(report / 'source_identity.json').write_text(json.dumps(identities, indent=2)+'\n', encoding='utf8')
(report / 'source_base_commit.txt').write_text(base_commit+'\n', encoding='ascii')
(report / 'source_commit.txt').write_text('PENDING_VALIDATED_SOURCE_COMMIT\n', encoding='ascii')
changes = []
baseline_map = {item['path']: item['sha256'] for item in baseline}
for item in identities:
    if item['path'] != 'project_1.xpr':
        assert sha256((build / item['path']).read_bytes()).hexdigest() == item['sha256'], item['path']
    if baseline_map.get(item['path']) != item['sha256']:
        changes.append({'path': item['path'], 'before_sha256': baseline_map.get(item['path']),
                        'after_sha256': item['sha256']})
(report / 'source_changes.json').write_text(json.dumps(changes, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
print(f'PREPARED {build}; base_commit={base_commit}; input_files={len(identities)}; changed_files={len(changes)}', flush=True)
