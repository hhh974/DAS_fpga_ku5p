"""打包已通过52项测试的匹配Qt程序，补充官方MSVC运行库并核对DLL依赖。"""
from pathlib import Path
from hashlib import sha256
import json
import re
import shutil
import subprocess

root = Path('D:/vivado_project/H7_KU5P')
report = root / '_report/b5'
candidate = root / '_report/d4/stage/host/H7_CaptureControl'
current = root / 'host/H7_CaptureControl'
release = candidate / 'build-msvc64/release'
output = report / 'output/host_capture_control'
source_commit = (report / 'source_commit.txt').read_text().strip()
assert re.fullmatch(r'[0-9a-f]{40}', source_commit), 'Validated source commit is pending'
assert not output.exists(), 'Refuse to overwrite a prepared host package'
source_checks = []
for source in current.rglob('*'):
    if source.is_file() and source.suffix in {'.cpp', '.h', '.ps1', '.pro'}:
        assert source.read_bytes() == (candidate / source.relative_to(current)).read_bytes(), str(source)
        source_checks.append({'path':str(source.relative_to(current)).replace('\\','/'),
                              'sha256':sha256(source.read_bytes()).hexdigest()})
assert len(source_checks) == 15, len(source_checks)
output.mkdir(parents=True)
provenance = []
for source in release.rglob('*'):
    if source.is_file() and source.suffix.lower() in {'.exe', '.dll'}:
        destination = output / source.relative_to(release)
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)
        provenance.append({'path':str(destination.relative_to(output)).replace('\\','/'),
                           'source':str(source),'sha256':sha256(source.read_bytes()).hexdigest()})
crt = Path('C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/VC/Redist/MSVC/14.44.35112/x64/Microsoft.VC143.CRT')
for source in crt.glob('*.dll'):
    destination = output / source.name
    assert not destination.exists()
    shutil.copy2(source, destination)
    provenance.append({'path':source.name,'source':str(source),'sha256':sha256(source.read_bytes()).hexdigest()})
dumpbin = Path('C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/VC/Tools/MSVC/14.44.35207/bin/Hostx64/x64/dumpbin.exe')
available = {path.name.lower() for path in output.rglob('*') if path.is_file()}
dependencies = {}
for binary in output.rglob('*'):
    if not binary.is_file() or binary.suffix.lower() not in {'.dll','.exe'}:
        continue
    text = subprocess.check_output([str(dumpbin), '/dependents', str(binary)]).decode(errors='replace')
    imported = re.findall(r'^\s+([A-Za-z0-9_.-]+\.dll)\s*$', text, re.M)
    missing = [name for name in imported if name.lower() not in available
               and not (Path('C:/Windows/System32') / name).is_file()
               and not name.lower().startswith(('api-ms-win-', 'ext-ms-win-'))]
    assert not missing, (binary, missing)
    dependencies[str(binary.relative_to(output))] = imported
assert (output / 'platforms/qwindows.dll').is_file()
readme = f'''配套上位机：capture_control.exe（Windows x64）
本包工程提交：{source_commit}
主机测试基线：f16161bb5921b5997640b706053f084d0b85b04c；15个主机源码文件逐字节相同。
Qt 6.8.3 / MSVC 2022 Release；52项模拟DMA和写盘测试通过。
本目录已包含Qt插件及MSVC运行库；运行时保留完整目录结构。
需要Windows及已安装的XDMA驱动；没有打包或安装内核驱动。
要求配套会话接口2的FPGA：幅相协议6/125 MS/s，RAW协议5/500 MS/s。
窗口点数仍为抽取前源点：5000=10us；50000=100us（约10km）。
幅相输出点数是源点数的1/4。默认缓冲4096MiB，首次测试可改为256MiB。
开始采集后等待J8外部上升沿；停止时等待最终数据写完。
不要将本程序配合旧BIT使用。操作顺序见上一级BOARD_TEST_README.txt。
'''
(output / 'README.txt').write_text(readme,encoding='utf8')
manifest = {'source_commit':source_commit,
            'tested_host_source_commit':'f16161bb5921b5997640b706053f084d0b85b04c',
            'source_files_verified':source_checks,
            'tests':'52 passed, 0 failed; no XDMA accessed',
            'dependency_scan':'PASS: application-local or Windows system dependencies',
            'files':provenance,'imports':dependencies}
(report / 'host_runtime_audit.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print(f'PASS host runtime package: {len(provenance)} binaries, dependency scan complete; hardware not accessed')
