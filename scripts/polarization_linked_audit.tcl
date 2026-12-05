# 在布局前检查完整链接网表，阻止功能黑盒或严重 CDC 进入实现。
set report_root [file normalize [file join [file dirname [info script]] ../_report/polarization_xy_full/manual]]
if {[info exists ::env(H7_XY_REPORT_DIR)]} {set report_root $::env(H7_XY_REPORT_DIR)}
file mkdir $report_root
# 保留链接后的实际网表，便于审核检查脚本或定位故障时直接复现。
write_checkpoint -force $report_root/linked_design.dcp
set audit_errors {}
set blackboxes [get_cells -hier -quiet -filter {IS_BLACKBOX == 1}]
set fp [open $report_root/linked_blackboxes.txt w]
# ILA 与工具自动插入的 dbg_hub 在 opt_design 中实现；还须被工具识别为调试核。
# 布线后的导出检查仍要求所有黑盒为零。
foreach cell $blackboxes {
    puts $fp "$cell REF_NAME=[get_property REF_NAME $cell]"
    if {$cell ni {ila_data u_ila_ddr4 dbg_hub} || [llength [get_debug_cores -quiet $cell]] != 1} {
        lappend audit_errors "Unresolved functional blackbox: $cell"
    }
}
close $fp
foreach pattern {u_capture_session/* u_ddr4_cap/u_fifo u_ddr4_cap/u_writer/*} {
    if {![llength [get_cells -hier -quiet -filter "NAME =~ $pattern"]]} {
        lappend audit_errors "Missing capture structure: $pattern"
    }
}
foreach hierarchy {ui_ad9694_config/ui_spi_tx_inst ui_lmk04828_config/ui_spi_tx_inst} {
    set pin [get_pins -quiet $hierarchy/spi_clk_reg/C]
    if {[llength $pin] != 1} {lappend audit_errors "Missing SPI clock pin: $hierarchy"; continue}
    set clock [get_clocks -quiet -of_objects $pin]
    if {[llength $clock] != 1 || abs([get_property PERIOD $clock] - 10.0) > 0.001} {
        lappend audit_errors "SPI source clock changed: $hierarchy"
    }
}
set fp [open $report_root/linked_capture_clocks.txt w]
foreach {pin_name expected_period} {u_ddr4_cap/u_fifo/wr_clk 4.000 u_ddr4_cap/u_fifo/rd_clk 3.333} {
    set pin [get_pins -quiet $pin_name]
    if {[llength $pin] != 1} {lappend audit_errors "Missing capture clock pin: $pin_name"; continue}
    set clock [get_clocks -quiet -of_objects $pin]
    if {[llength $clock] != 1} {lappend audit_errors "Missing capture clock: $pin_name"; continue}
    set period [get_property PERIOD $clock]
    puts $fp "$pin_name CLOCK=$clock PERIOD=$period"
    if {abs($period - $expected_period) > 0.002} {lappend audit_errors "Capture clock period changed: $pin_name"}
}
# 两级故障同步器必须保留在 ADC 域；确保完整构建使用了修复后的源码。
foreach name {write_timeout_adc_sync_reg write_error_adc_sync_reg} {
    for {set stage 0} {$stage < 2} {incr stage} {
        set cell_name [format {u_ddr4_cap/%s[%d]} $name $stage]
        set cell [get_cells -hier -quiet -filter "NAME == $cell_name"]
        if {[llength $cell] != 1 || ![get_property ASYNC_REG $cell]} {
            lappend audit_errors "Missing fault synchronizer: $cell_name"
            continue
        }
        puts $fp "$cell ASYNC_REG=[get_property ASYNC_REG $cell]"
    }
}
close $fp
report_cdc -details -file $report_root/linked_cdc.rpt
report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -file $report_root/linked_timing.rpt
set fp [open $report_root/linked_cdc.rpt r]
set cdc_text [read $fp]
close $fp
if {[regexp -line {^CDC-[0-9]+[ \t]+Critical[ \t]+[1-9]} $cdc_text]} {
    lappend audit_errors "Critical CDC remains in linked design"
}
set fp [open $report_root/linked_audit_result.txt w]
puts $fp "ERROR_COUNT=[llength $audit_errors]"
foreach issue $audit_errors {puts $fp $issue}
close $fp
if {[llength $audit_errors]} {error [join $audit_errors "\n"]}
puts {PASS linked full design structure and CDC audit}
