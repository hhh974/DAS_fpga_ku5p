"""在现有独立黄金测试台中补充50000源点窗口，不改活动源码。"""
from pathlib import Path
import importlib.util
import json

root = Path('D:/vivado_project/H7_KU5P')
report = root / '_report/b4'
vivado = Path('E:/2026.1/Vivado')
spec = importlib.util.spec_from_file_location('window_runner', root / 'verification/run_window_checks.py')
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
fifo = Path('D:/vbuild/H7_20261124_led/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v')
cap = root / 'uisrc/06_ddr4_capture'
glbl = vivado / 'data/verilog/src/glbl.v'
xpm = vivado / 'data/ip/xpm/xpm_cdc/hdl/xpm_cdc.sv'
slave = root / 'ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg_slave_lite_v1_0_S00_AXI.v'

for top in ['tb_window_config', 'tb_window_capture']:
    directory = report / 'ten_km_verified' / top
    directory.mkdir(parents=True, exist_ok=True)
    source = (root / 'verification' / (top + '.v')).read_text(encoding='utf8')
    if top == 'tb_window_config':
        # 保持原测试的32位低游标回卷历史，再校验完整逻辑号；不能凭空跳过一个epoch。
        anchor = "        check_geometry(5000,0,64'h100000008,0);"
        assert source.count(anchor) == 1
        source = source.replace(anchor, anchor + '\n        check_geometry(50000,0,64\'h100000009,0);')
        inputs = [cap / 'capture_window_config.v', glbl]
    else:
        anchor = '        wait(!status_memory[238] && status_memory[63:32]==6);'
        assert source.count(anchor) == 1
        source = source.replace(anchor, '''        // 10km近似窗口：50000源点，100us，幅相12500点，DDR跨度50016。
        write_reg(8,50000,15,0,0);
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
''' + anchor)
        inputs = [slave, *[cap / (name + '.v') for name in ['capture_window_config',
                  'window_capture_writer', 'fdma_frame_wr', 'capture_ring_manager',
                  'fdma_write_arbiter']], fifo, glbl]
        (directory / 'window_test_mode.mem').write_text('00000000\n', encoding='ascii')
    staged = directory / (top + '.v')
    staged.write_text(source, encoding='utf8')
    runner.run([str(vivado / 'bin/xvlog.bat'), '--sv', str(xpm),
                *[str(path) for path in inputs], str(staged)], directory, 'compile')
    runner.run([str(vivado / 'bin/xelab.bat'), top, 'glbl', '-s', top + '_10km',
                '--standalone', '--mt', 'off', '-L', 'unisims_ver', '-L', 'unimacro_ver'],
               directory, 'elaborate')
    runner.run([str(directory / 'axsim.bat')], directory, 'simulate', require_pass=True)
print('PASS 50000-source-sample configuration and full data/DDR window integration', flush=True)
