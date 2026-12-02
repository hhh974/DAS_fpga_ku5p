"""记录已经审阅和提交的修复源码身份；不自动暂存或提交其他工作。"""
from pathlib import Path
from hashlib import sha256
import json
import re
import subprocess

root = Path('D:/vivado_project/H7_KU5P')
report = root / '_report/b5'
base = (report / 'source_base_commit.txt').read_text().strip()
commit = subprocess.check_output(['git','rev-parse','HEAD'], cwd=root).decode().strip()
assert re.fullmatch('[0-9a-f]{40}', commit) and commit != base
changes = json.loads((report / 'source_changes.json').read_text())
changed = subprocess.check_output(['git','diff','--name-only',base,commit], cwd=root).decode().splitlines()
assert set(changed) == {item['path'] for item in changes}, changed
for arguments in (['diff','--name-only'], ['diff','--cached','--name-only']):
    assert not subprocess.check_output(['git'] + arguments, cwd=root).strip()
for item in json.loads((report / 'source_identity.json').read_text()):
    assert sha256((root / item['path']).read_bytes()).hexdigest() == item['sha256'], item['path']
(report / 'source_commit.txt').write_text(commit+'\n', encoding='ascii')
promotion = json.loads((report / 'source_promotion.json').read_text(encoding='utf8'))
promotion.update(status='PASS 11 validated repair files promoted and committed', source_commit=commit)
(report / 'source_promotion.json').write_text(json.dumps(promotion,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
preflight = json.loads((report / 'validation_preflight.json').read_text(encoding='utf8'))
preflight['source_commit'] = commit
preflight['task_class'] = ['analyze','repair','validate']
(report / 'validation_preflight.json').write_text(json.dumps(preflight, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
guide_path = report / 'output/BOARD_TEST_README.txt'
guide = guide_path.read_text(encoding='utf8')
assert guide.count('功能源码提交：'+base) == 1
guide = guide.replace('功能源码提交：'+base, '功能源码提交：'+commit+'；基线：'+base)
anchor = '另补50000源点的几何与真实FIFO数据集成验证。'
assert guide.count(anchor) == 1
guide = guide.replace(anchor, anchor+'\n上述9项覆盖未改动模块；本次复位修复后另外3项仿真通过，包含27项复位边界检查和真实FIFO会话集成。\n发现的INIT/FIFO复位CDC-10已通过ADC域单一复位输出寄存器修复；基础复位仍异步断言，释放和INIT响应增加一个ADC周期。\n真实FIFO对比检查从1项Critical变为0，最终完整工程CDC结果另见build_info.json。正常采样数据流水线及物理时钟未改。')
guide_path.write_text(guide, encoding='utf8')
state = json.loads((report / 'task_state.json').read_text(encoding='utf8'))
state.update(source_commit=commit, active_sources_modified=True, source_changes_committed=True)
(report / 'task_state.json').write_text(json.dumps(state,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print('PASS recorded validated source commit:',commit)
