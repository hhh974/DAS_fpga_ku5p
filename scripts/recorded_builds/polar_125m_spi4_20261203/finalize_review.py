"""实现和暂存镜像校验通过后汇总复核证据；封包完整性由 package_release 独立完成。"""
from pathlib import Path
from hashlib import sha256
import collections
import json
import re

report = Path(__file__).resolve().parent
info = json.loads((report / 'output/build_info.json').read_text(encoding='utf8'))
assert info['status'].startswith('PASS:')
assert (report / 'output/BUILD_COMPLETE.ok').is_file()
review = json.loads((report.parent / 'b4/review_findings.json').read_text(encoding='utf8'))
review['source_commit'] = info['source_commit']
review['source_base_commit'] = info['source_base_commit']
review['source_rtl_modified'] = True
review['repair'] = json.loads((report / 'repair_validation.json').read_text())
assert review['repair']['status'].startswith('PASS')
changes = json.loads((report / 'source_changes.json').read_text())
review['source_changes'] = changes
review['confirmed'] = [
    'Full rebuilt top synthesis and routed implementation passed final physical checks',
    'Full-design linked and routed CDC reports contain no Critical paths after registered reset repair',
    'Three repaired reset/session simulations passed, including real configured FIFO integration',
    'Seven unchanged-module regressions and two 50000-point window scenarios passed before the reset repair',
    'Actual linked register IP checkpoint has verified 232-bit command and 640-bit response',
    'Configured JESD width audit and actual linked ARVALID GND driver checks passed',
    'BIT/BIN payload identity, LTX UUID and probe layout, SPIx4 properties and Flash address range passed',
    'Validated source snapshot matches all staged build inputs; promotion and publication are separately guarded',
]
review['required_final_checks'] = []
review['archive_validation'] = 'Performed separately by package_release.py and published-copy hash checks'
review['synthesis_warning_review'].append({
    'warning':'OOC IP assumed clocks differ from actual top clocks',
    'finding':'Actual linked/routed ADC clock remains 4 ns. Final setup, hold and pulse checks pass at actual top requirements; IP OOC assumptions were not used to relax clock constraints.'})
review['native_skill_boundary'] = 'Native strict gates are not all passed; repaired top/helper gates were rerun, unchanged-module gate evidence is retained. Independent Vivado and simulation evidence is reported separately.'
review['test_attempt_notes'] += [
    'b4 full build stopped after discovering CDC-10; it was not released as a passed build.',
    'Restricted xelab C compilation failed; same elaborate command passed in allowed execution environment, then all three repaired simulations passed.',
    'Direct IP checkpoint probe import was incompatible with this flow; read_ip loaded the real FIFO, with no remaining black boxes, and before/after CDC proof passed.',
    'Copied interrupted synth/impl/.jobs state was moved into an isolated backup after confirming no active build process; completed same-source IP runs were retained before relaunch.',
]
review['physical_checks'] = {key:info[key] for key in ('timing','timing_coverage','cdc','bus_skew','clock_routes_verified','implementation_critical_messages')}
review['clock_guidance_review'] = info['clock_guidance_at_route_start']
timing_text = (report / 'post_route_timing.rpt').read_text(errors='replace')
hold_sections = []
for match in re.finditer(r'Slack \((?:MET|VIOLATED)\)\s*:\s*(-?[0-9.]+)ns', timing_text):
    section = timing_text[match.start():match.start()+6500].split('Location')[0]
    if 'Path Type:              Hold' in section and float(match.group(1)) == info['timing']['whs_ns']:
        hold_sections.append(section.strip())
period_rows = []
for line in timing_text.splitlines():
    fields = re.split(r'\s{2,}', line.strip())
    if len(fields) == 9 and fields[0] in ('Min Period', 'Max Period', 'Low Pulse Width', 'High Pulse Width'):
        try:
            margin = float(fields[6])
        except ValueError:
            continue
        if margin <= 0.0:
            period_rows.append(fields)
assert hold_sections and all('ila_data/inst/' in section for section in hold_sections)
assert len(period_rows) == 9 and all(row[0] == 'Min Period' and row[2].startswith('PCIE40E4/') and float(row[6]) == 0.0 for row in period_rows)
review['timing_margin_review'] = {
    'worst_hold_paths': hold_sections, 'zero_margin_period_checks': period_rows,
    'finding': 'Worst hold +0.002 ns is inside generated ila_data on mmcm_clkout5; nine zero-margin minimum-period checks are PCIe hard-block clocks at their configured nominal limits. All are MET; no frequency or timing requirement was relaxed.',
}
license_logs = [report / 'build.log', Path(info['isolated_build']) / 'project_1.runs/impl_1/runme.log']
license_warnings = []
for log in license_logs:
    for line in log.read_text(encoding='utf8', errors='replace').splitlines():
        if re.match(r'^(?:WARNING|CRITICAL WARNING|ERROR):', line) and re.search(
                r'licen[sc]e|evaluat|time[- ]limited|time[- ]out.*bitstream', line, re.I):
            license_warnings.append({'log': str(log), 'message': line})
assert not license_warnings, license_warnings
review['license_log_review'] = {
    'status': 'PASS no license/evaluation/time-limited warnings in completed build and implementation logs',
    'log_sha256': {str(log): sha256(log.read_bytes()).hexdigest() for log in license_logs},
    'scope': 'Log review only; does not independently certify every installed IP license entitlement',
}
paths = ('post_route_timing.rpt', 'post_route_cdc.rpt', 'post_route_drc.rpt',
         'post_route_bus_skew.rpt', 'post_route_check_timing.rpt', 'post_route_methodology.rpt',
         'linked_jesd_read_control.txt', 'synth_capture_reset.txt', 'repair_validation.json')
review['evidence_hashes'] = {name:sha256((report / name).read_bytes()).hexdigest() for name in paths}
review['synthesis_warning_delta'] = json.loads((report / 'synthesis_warning_delta.json').read_text())
assert not review['synthesis_warning_delta']['new_or_increased']
review['linked_cdc_comparison'] = json.loads((report / 'linked_cdc_review.json').read_text())
warning_destinations = collections.Counter()
routed_warning_rows = collections.Counter()
expected_multibit_paths = {
    ('u_freqm/gray_t_reg[31:0]/C', 'u_freqm/g1_reg[31:0]/D'),
}
for core, high_bit in (('ila_data', 14), ('u_ila_ddr4', 12)):
    prefix = core + '/inst/ila_core_inst/'
    expected_multibit_paths.add((prefix+'u_ila_regs/reg_stream_ffd/I_EN_CTL_EQ1.U_CTL/xsdb_reg_reg[15:0]/C', prefix+'debug_data_in_sync1_reg[15:0]/D'))
    expected_multibit_paths.add((prefix+f'u_ila_cap_ctrl/u_cap_addrgen/i_o_to_64k.cfg_data_vec_reg[{high_bit}:1]/C', prefix+f'u_ila_cap_ctrl/u_cap_addrgen/cfg_data_vec_sync1_reg[{high_bit}:1]/D'))
seen_multibit_paths = set()
for line in (report / 'post_route_cdc.rpt').read_text().splitlines():
    if not re.match(r'^\s*\d+\s+CDC-(?:6|15)\s+Warning', line):
        continue
    fields = re.split(r'\s{2,}', line.strip())
    source, destination = fields[-2:]
    if 'CDC-6' in fields:
        assert (source, destination) in expected_multibit_paths, fields
        seen_multibit_paths.add((source, destination))
    else:
        assert destination.startswith(('jesd204b_interface_inst/jesd204c_rx_inst/', 'system_i/system_i/', 'dbg_hub/inst/', 'ila_data/inst/', 'u_ila_ddr4/inst/')), fields
    routed_warning_rows[(fields[1], source, destination)] += 1
    warning_destinations[fields[1]+':'+ '/'.join(destination.split('/')[:2])] += 1
assert seen_multibit_paths == expected_multibit_paths
previous_cdc_path = report.parent / 'bitstream_pcie_led_20261124/post_route_cdc.rpt'
previous_warning_rows = collections.Counter()
for line in previous_cdc_path.read_text().splitlines():
    if re.match(r'^\s*\d+\s+CDC-(?:6|15)\s+Warning', line):
        fields = re.split(r'\s{2,}', line.strip())
        previous_warning_rows[(fields[1], fields[-2], fields[-1])] += 1
assert routed_warning_rows == previous_warning_rows, 'New routed CDC warning paths need independent review'
review['routed_cdc_warning_destinations'] = dict(warning_destinations)
review['routed_cdc_reference_comparison'] = {'warning_source_destination_multisets_identical': True, 'previous_report_sha256': sha256(previous_cdc_path.read_bytes()).hexdigest(), 'warning_rows_checked': sum(routed_warning_rows.values())}
review['cdc_warning_review'] = 'Routed CDC-6 has one registered Gray frequency-counter path with max-delay/bus-skew constraints and four generated ILA control-bus paths. CDC-15 paths are inside generated JESD/BD/debug IP. All 1067 warning source/destination rows match the previous routed release exactly; this does not replace hardware validation. Linked and routed counts differ because debug cores are implemented after linking. No custom waiver was added for this reset repair.'
review['external_port_timing_review'] = {
    'external_measurement_pending': ['jesd_sysref_p', 'AD9694_SYNC1_P', 'AD9694_SYNC2_P'],
    'mig_managed_reset_without_generic_output_delay': 'ddr4_rtl_0_reset_n; startup sequence and calibration still require hardware verification',
    'asynchronous_inputs_with_existing_false_paths': ['pcie_perst_n', 'sync_fpga'],
    'control_outputs_with_existing_false_paths': ['LMK04828_SPI_RESET', 'led_pcie_link', 'led_pcie_reset_released'],
    'clock_outputs': ['AD9694_SPI_SCLK', 'LMK04828_SPI_CLK'],
    'scope': 'Internal unconstrained endpoints are zero; external interfaces are not claimed fully measured or timed',
}
methodology = (report / 'post_route_methodology.rpt').read_text(errors='replace')
review['methodology_summary_rows'] = [line.strip() for line in methodology.splitlines()
    if re.match(r'^\|\s*[A-Z]+-\d+', line)]
review['methodology_warning_review'] = [
    'LUTAR-1: 23 entries are inside generated debug/JESD/MIG/XDMA IP; the remaining entry is ddr_dci_startup feeding MIG reset',
    'ddr_dci_startup invariant: reset_dci falls once while locked_sync remains zero; after that reset_dci stays zero and only locked_sync[2] controls mig_reset. Existing startup/lock-loss simulation passed; no new combinational-reset change was made here',
    'TIMING-18: SYSREF input and two ADC SYNC outputs still require external timing measurements',
    'Four additional TIMING-18 warnings name SPI CS/SDIO relative to parent sys_clk_100m. These same ports have explicit max/min delays relative to their external generated SCLKs; linked effective 50 ns setup / -40 ns hold requirements were separately checked. Warnings are retained',
    'TIMING-9 was reviewed together with detailed final CDC coverage; no Critical CDC is accepted',
    'XDCB-5: four runtime-efficiency warnings refer to generated ILA constraint queries',
    'CLKC-56: existing system MMCM lacks fixed LOC; final actual clock routing and timing are checked independently',
]
drc = (report / 'post_route_drc.rpt').read_text(errors='replace')
previous_drc_path = report.parent / 'bitstream_pcie_led_20261124/post_route_drc.rpt'
previous_drc = previous_drc_path.read_text(errors='replace')
drc_pattern = r'^\|\s*([A-Z]+-\d+)\s*\|\s*(Warning|Advisory)\s*\|.*?\|\s*(\d+)\s*\|'
current_rows = re.findall(drc_pattern, drc, re.M)
previous_rows = re.findall(drc_pattern, previous_drc, re.M)
review['drc_warning_review'] = {
    'rows': current_rows, 'same_rule_severity_counts_as_previous_release': current_rows == previous_rows,
    'previous_report_sha256': sha256(previous_drc_path.read_bytes()).hexdigest(),
    'objects_reviewed': [
        'DPOP-4: two CORDIC generated DSPs; changing pipeline stages would change existing latency',
        'PDCN-1569: three debug-hub LUT warnings and one generated capture-FIFO LUT warning about connected inputs unused by the LUT equation',
        'REQP-1858: all 22 BRAM collision advisories are inside generated XDMA PCIe IP; hardware traffic remains untested',
        'REQP-1877: four unused additional MIG UI-clock buffers',
        'RTSTAT-10: no-load nets retained by generated/debug logic; independent final routable-net audit passed',
        'AVAL-155: eight generated complex-multiplier DSP power advisories',
    ],
    'scope': 'No DRC Error/Critical; historical warning-count comparison is not a proof of hardware behavior',
}
review['final_review_complete'] = True
(report / 'review_findings.json').write_text(json.dumps(review, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
print('PASS finalized physical/source review; archive checks remain separate package step')
