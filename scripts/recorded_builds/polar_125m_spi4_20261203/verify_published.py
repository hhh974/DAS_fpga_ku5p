"""对实际发布副本、ZIP 成员和脚本来源做独立回读，不修改镜像或 Git。"""
from pathlib import Path, PurePosixPath
from hashlib import sha256
from zipfile import ZipFile
import ast
import json
import subprocess

root = Path('D:/vivado_project/H7_KU5P')
report = root / '_report/b5'
release = root / 'releases/polar_125m_spi4_20261203'
output = release / 'artifacts/output'
snapshot = root / 'scripts/recorded_builds/polar_125m_spi4_20261203'


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


manifest = json.loads((release / 'manifest.json').read_text(encoding='utf8'))
info = json.loads((output / 'build_info.json').read_text(encoding='utf8'))
assert info['status'].startswith('PASS:') and info['publication_ready'] is True
assert info['source_commit'] == manifest['source_commit']
assert info['hardware_verified'] is False and manifest['hardware_verified'] is False
subprocess.run(['git', 'merge-base', '--is-ancestor', info['source_commit'], 'HEAD'],
               cwd=root, check=True)

members = {entry['path']: entry for entry in manifest['files']}
assert len(members) == len(manifest['files']), 'Duplicate manifest member'
actual = {path.relative_to(output).as_posix() for path in output.rglob('*') if path.is_file()}
assert actual == set(members) | {'SHA256SUMS.txt'}, 'Published file inventory differs'
for name, entry in members.items():
    relative = PurePosixPath(name)
    assert not relative.is_absolute() and '..' not in relative.parts
    path = output / name
    assert path.stat().st_size == entry['bytes'] and digest(path) == entry['sha256'], name
checksum_text = ''.join(f"{entry['sha256']}  {entry['path']}\n" for entry in manifest['files'])
assert (output / 'SHA256SUMS.txt').read_text(encoding='utf8') == checksum_text
assert (release / 'SHA256SUMS.txt').read_bytes() == (output / 'SHA256SUMS.txt').read_bytes()

archive = release / 'artifacts' / manifest['archive']['name']
assert archive.stat().st_size == manifest['archive']['bytes']
assert digest(archive) == manifest['archive']['sha256']
with ZipFile(archive) as package:
    assert package.testzip() is None
    assert len(package.namelist()) == len(actual) == manifest['archive']['members_verified']
    assert set(package.namelist()) == actual
    for name in actual:
        assert sha256(package.read(name)).hexdigest() == digest(output / name), name

provenance = json.loads((snapshot / 'provenance.json').read_text(encoding='utf8'))
python_count = 0
for entry in provenance:
    path = snapshot / entry['name']
    assert path.stat().st_size == entry['bytes'] and digest(path) == entry['sha256'], path
    assert digest(Path(entry['source'])) == entry['sha256'], entry['source']
    if path.suffix == '.py':
        ast.parse(path.read_text(encoding='utf-8-sig'), filename=str(path))
        python_count += 1

changes = json.loads((report / 'source_changes.json').read_text(encoding='utf8'))
assert len(changes) == 11
for entry in changes:
    assert digest(root / entry['path']) == entry['after_sha256'], entry['path']
guide = (output / 'BOARD_TEST_README.txt').read_text(encoding='utf8')
assert '功能源码提交：' + info['source_commit'] in guide and 'PENDING' not in guide
result = {
    'status': 'PASS published inventory, SHA-256, ZIP CRC/members, script provenance and Python syntax',
    'source_commit': info['source_commit'], 'published_members_verified': len(actual),
    'script_provenance_files': len(provenance), 'python_scripts_syntax_checked': python_count,
    'promoted_source_files_verified': len(changes),
    'archive_sha256': manifest['archive']['sha256'], 'hardware_verified': False,
}
(report / 'published_validation.json').write_text(
    json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
print(json.dumps(result, ensure_ascii=False, indent=2))
