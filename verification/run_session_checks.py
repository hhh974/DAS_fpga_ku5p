"""会话控制与真实FIFO窗口链的独立xsim回归，不访问板卡。"""
from pathlib import Path
import argparse
import subprocess

def run(command, cwd, label, passed=False):
    log=cwd/(label+'.log')
    with log.open('w',encoding='utf8') as stream:
        result=subprocess.run(command,cwd=cwd,stdout=stream,stderr=subprocess.STDOUT,timeout=900)
    text=log.read_text(encoding='utf8',errors='replace')
    if result.returncode or 'ERROR:' in text or 'Fatal:' in text or (passed and 'PASS' not in text):
        raise RuntimeError(f'{label}: {text[-4000:]}')
    print(f'PASS {cwd.name}/{label}',flush=True)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root',type=Path,default=Path(__file__).resolve().parents[1])
    parser.add_argument('--vivado',type=Path,default=Path('E:/2026.1/Vivado'))
    parser.add_argument('--fifo-netlist',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args();root=args.root.resolve();vivado=args.vivado.resolve()
    cap=root/'uisrc/06_ddr4_capture';xpm=vivado/'data/ip/xpm/xpm_cdc/hdl/xpm_cdc.sv'
    glbl=vivado/'data/verilog/src/glbl.v'
    cases={
        'tb_capture_adc_reset':[cap/'capture_adc_reset.v'],
        'tb_capture_session':[cap/'capture_session_control.v'],
        'tb_session_window':[cap/(name+'.v') for name in ['capture_adc_reset','capture_session_control','capture_window_config','window_capture_writer','fdma_frame_wr','capture_ring_manager','fdma_write_arbiter']]+[root/'ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg_slave_lite_v1_0_S00_AXI.v',args.fifo_netlist.resolve()]
    }
    for top,sources in cases.items():
        fifo=args.fifo_netlist.resolve()
        if fifo in sources and fifo.parent.name=='sim':
            sources += [fifo.parent.parent/'hdl/fifo_generator_v13_2_vl_sim_rfs.v',
                        fifo.parent.parent/'simulation/fifo_generator_vlog_beh.v']
        cwd=args.output.resolve()/top;cwd.mkdir(parents=True,exist_ok=True)
        run([str(vivado/'bin/xvlog.bat'),'--sv',str(xpm),str(glbl),*[str(p) for p in sources],str(root/'verification'/(top+'.v'))],cwd,'compile')
        run([str(vivado/'bin/xelab.bat'),top,'glbl','-s',top+'_sim','--standalone','--mt','off','-L','unisims_ver','-L','unimacro_ver'],cwd,'elaborate')
        run([str(cwd/'axsim.bat')],cwd,'simulate',True)

if __name__=='__main__':main()
