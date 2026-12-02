set report_root [file dirname [file normalize [info script]]]
set audit_file [open [file join $report_root synth_structure.txt] w]
foreach signal_group {
    {u_freqm/gray_t_reg*}
    {u_freqm/g1_reg*}
    {u_freqm/g2_reg*}
    {u_freqm/g3_reg*}
    {u_ddr4_cap/armed_status_adc_reg}
    {u_ddr4_cap/capture_running_status_adc_reg}
    {u_ddr_dci_startup/u_dcirst}
} {
    set cells [get_cells -quiet -hier -filter "NAME =~ $signal_group"]
    puts $audit_file "GROUP=$signal_group COUNT=[llength $cells]"
    foreach cell $cells {puts $audit_file "$cell [get_property REF_NAME $cell]"}
    if {[string match {u_freqm/*} $signal_group]} {
        if {[llength $cells] != 32} {error "Expected 32 frequency counter/synchronizer cells: $signal_group"}
        foreach cell $cells {
            if {![string match {FD*} [get_property REF_NAME $cell]]} {error "Frequency CDC was not implemented with flip-flops: $cell"}
            if {[string match {u_freqm/g[123]_reg*} $signal_group]} {
                set async_attribute [get_property ASYNC_REG $cell]
                if {![string is true -strict $async_attribute]} {error "ASYNC_REG missing from $cell"}
            }
        }
    } elseif {[llength $cells] != 1} {error "Expected one preserved repair cell: $signal_group"}
}
close $audit_file
puts {BUILD_STAGE:SYNTHESIS_CDC_STRUCTURE_AUDITED}

# 检查会话与四倍抽取逻辑确实进入本次顶层综合网表。
set feature_file [open $report_root/synth_feature_cells.txt w]
foreach pattern {u_capture_session/* u_ddr4_cap/polar_first_adc_reg* u_ddr4_cap/polar_pair_adc_reg* u_ddr4_cap/u_fifo u_ddr4_cap/u_writer/*} {
    set found [get_cells -quiet -hierarchical -filter "NAME =~ $pattern"]
    puts $feature_file "$pattern COUNT=[llength $found]"
    if {[llength $found] == 0} {error "Required current-source structure missing: $pattern"}
}
close $feature_file
puts {BUILD_STAGE:SESSION_AND_DECIMATION_STRUCTURE_CONFIRMED}


set reset_cells [get_cells -quiet -hier -filter {NAME =~ *capture_release_adc_reg}]
if {[llength $reset_cells] != 1} {error "Expected one capture reset source register"}
set reset_cell [lindex $reset_cells 0]
if {![string match {FD*} [get_property REF_NAME $reset_cell]]} {error "Capture reset source is not a flip-flop"}
set reset_fp [open $report_root/synth_capture_reset.txt w]
puts $reset_fp "$reset_cell REF=[get_property REF_NAME $reset_cell]"
close $reset_fp
puts {BUILD_STAGE:CAPTURE_RESET_REGISTER_CONFIRMED}
