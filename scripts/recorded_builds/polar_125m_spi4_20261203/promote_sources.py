"""完整实现和暂存镜像验证通过后，带基线守卫及备份推广本次 11 个修复文件。"""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZIP_DEFLATED
import json
import shutil
import subprocess

root = Path('D:/vivado_project/H7_KU5P')
report = root / '_report/b5'
stage = report / 'stage'

def digest(path):
    return sha256(path.read_bytes()).hexdigest()

info = json.loads((report / 'output/build_info.json').read_text(encoding='utf8'))
assert info['status'].startswith('PASS:') and info['publication_ready'] is False
assert info['source_snapshot_state'] == 'staged repair validated before promotion'
assert (report / 'output/BUILD_COMPLETE.ok').is_file()
base_commit = (report / 'source_base_commit.txt').read_text().strip()
assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root).decode().strip() == base_commit
for arguments in (['diff', '--name-only'], ['diff', '--cached', '--name-only']):
    assert not subprocess.check_output(['git'] + arguments, cwd=root).strip(), 'Tracked working state changed'
baseline = json.loads((root / '_report/b4/source_identity.json').read_text())
for item in baseline:
    assert digest(root / item['path']) == item['sha256'], item['path']
identities = json.loads((report / 'source_identity.json').read_text())
for item in identities:
    assert digest(stage / item['path']) == item['sha256'], item['path']
changes = json.loads((report / 'source_changes.json').read_text())
assert len(changes) == 11
for item in changes:
    target = (root / item['path']).resolve()
    assert target.is_relative_to(root.resolve())
    if item['before_sha256'] is None:
        assert not target.exists(), target
    else:
        assert digest(target) == item['before_sha256'], target
    assert digest(stage / item['path']) == item['after_sha256'], item['path']
backup_path = report / 'source_prepromotion.zip'
staged_info = report / 'staged_build_info.json'
assert not staged_info.exists(), 'Do not replace the pre-promotion validation record'
shutil.copy2(report / 'output/build_info.json', staged_info)
with ZipFile(backup_path, 'x', compression=ZIP_DEFLATED) as backup:
    for item in changes:
        if item['before_sha256'] is not None:
            backup.write(root / item['path'], item['path'])
with ZipFile(backup_path) as backup:
    assert backup.testzip() is None
    for item in changes:
        if item['before_sha256'] is not None:
            assert sha256(backup.read(item['path'])).hexdigest() == item['before_sha256']
for item in changes:
    target = root / item['path']
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(stage / item['path'], target)
    assert digest(target) == item['after_sha256'], target
for item in identities:
    assert digest(root / item['path']) == item['sha256'], item['path']
(report / 'source_promotion.json').write_text(json.dumps({
    'status':'PASS 11 validated repair files promoted; commit still pending',
    'base_commit':base_commit, 'backup_sha256':digest(backup_path),
    'files':changes, 'validated_input_count':len(identities),
    'staged_validation_file':staged_info.name,
    'staged_validation_sha256':digest(staged_info),
}, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
print('PASS promoted 11 files with verified backup; review diff and commit locally next')
