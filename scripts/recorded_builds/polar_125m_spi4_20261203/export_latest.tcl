# 在同一份已布线设计中导出配套 BIT/LTX，并转换 SPI x4 BIN。
set build_reports [file dirname [file normalize [info script]]]
set build_output $build_reports/output
set build_name H7_DAS_125M_20261203_spi4
file mkdir $build_output
set_param general.maxThreads 2
puts {BUILD_STAGE:FINAL_ROUTE_AUDIT}
write_checkpoint -force $build_output/${build_name}_routed.dcp
report_route_status -file $build_reports/post_route_status.rpt
if {![report_route_status -boolean_check ROUTED_FULLY]} {error "Design is not fully routed"}
# 增量布线参考可能产生时钟复用提示，单独确认所有全局时钟网络实际已布通。
set clock_buffers [get_cells -hier -filter {REF_NAME =~ BUFG*}]
set clock_outputs [get_pins -of_objects $clock_buffers -filter {REF_PIN_NAME == O}]
set clock_nets [get_nets -segments -top_net_of_hierarchical_group -of_objects $clock_outputs]
if {[llength $clock_nets] == 0} {error "No global clock nets found"}
report_route_status -of_objects $clock_nets -file $build_reports/post_route_clock_routes.rpt
set clock_file [open $build_reports/post_route_clock_net_audit.txt w]
foreach clock_net $clock_nets {
    set clock_status [get_property ROUTE_STATUS $clock_net]
    puts $clock_file "$clock_net ROUTE_STATUS=$clock_status"
    if {$clock_status ni {ROUTED INTRASITE NOLOADS}} {error "Incomplete global clock route: $clock_net $clock_status"}
}
close $clock_file
foreach pair {
    {top_timing_summary_routed.rpt post_route_timing.rpt}
    {top_bus_skew_routed.rpt post_route_bus_skew.rpt}
    {top_drc_routed.rpt post_route_drc.rpt}
    {top_methodology_drc_routed.rpt post_route_methodology.rpt}
} {
    set native_report [file join [pwd] [lindex $pair 0]]
    if {![file isfile $native_report]} {error "Missing native report: $native_report"}
    file copy -force $native_report [file join $build_reports [lindex $pair 1]]
}
report_cdc -details -file $build_reports/post_route_cdc.rpt
report_io -file $build_reports/post_route_io.rpt
check_timing -verbose -file $build_reports/post_route_check_timing.rpt
report_clocks -file $build_reports/post_route_clocks.rpt
set fp [open $build_reports/post_route_timing.rpt r]
set timing_text [read $fp]
close $fp
if {![string match {*All user specified timing constraints are met.*} $timing_text]} {error "Final timing is not met"}
set fp [open $build_reports/post_route_drc.rpt r]
set drc_text [read $fp]
close $fp
if {[regexp {\|[ \t]*(Error|Critical Warning)[ \t]*\|} $drc_text]} {error "Blocking implementation DRC"}
if {[string match {*DCIRST-1*} $drc_text]} {error "DDR DCI reset check failed"}
set fp [open $build_reports/post_route_cdc.rpt r]
set cdc_text [read $fp]
close $fp
if {[regexp -line {^CDC-[0-9]+[ \t]+Critical[ \t]+[1-9]} $cdc_text]} {error "Critical CDC paths remain"}
set fp [open $build_reports/post_route_bus_skew.rpt r]
set skew_text [read $fp]
close $fp
if {[string match {*VIOLATED*} $skew_text]} {error "Bus skew violation"}

set fp [open $build_output/design_properties.txt w]
foreach name {PART CFGBVS CONFIG_VOLTAGE CONFIG_MODE BITSTREAM.GENERAL.COMPRESS BITSTREAM.CONFIG.CONFIGRATE BITSTREAM.CONFIG.SPI_BUSWIDTH BITSTREAM.CONFIG.SPI_FALL_EDGE BITSTREAM.CONFIG.SPI_32BIT_ADDR} {
    puts $fp "$name=[get_property $name [current_design]]"
}
foreach port {led_pcie_link led_pcie_reset_released pcie_perst_n} {
    puts $fp "$port PIN=[get_property PACKAGE_PIN [get_ports $port]] IOSTANDARD=[get_property IOSTANDARD [get_ports $port]]"
}
close $fp
if {[get_property BITSTREAM.CONFIG.SPI_BUSWIDTH [current_design]] != 4} {error "SPI_BUSWIDTH must be 4"}
set fp [open $build_output/debug_cores.txt w]
foreach core [get_debug_cores] {
    puts $fp "CORE=$core"
    foreach property [list_property $core] {puts $fp "$property=[get_property $property $core]"}
}
close $fp
foreach required_core {ila_data u_ila_ddr4} {
    if {[llength [get_debug_cores -quiet $required_core]] != 1} {error "Expected ILA is missing: $required_core"}
}
write_debug_probes -no_partial_ltxfile -force $build_output/${build_name}.ltx
write_bitstream -force $build_output/${build_name}.bit
set cfgmem [get_cfgmem_parts -quiet mt25qu256-spi-x1_x2_x4]
if {[llength $cfgmem] == 0} {error "Missing MT25QU256 configuration memory definition"}
write_cfgmem -format BIN -size 32 -interface SPIx4 -loadbit [list up 0x00000000 $build_output/${build_name}.bit] $build_output/${build_name}_mt25qu256.bin
set fp [open $build_output/BUILD_COMPLETE.ok w]
puts $fp "BIT=$build_output/${build_name}.bit"
puts $fp "LTX=$build_output/${build_name}.ltx"
puts $fp "BIN=$build_output/${build_name}_mt25qu256.bin"
close $fp
puts {BUILD_STAGE:BIT_LTX_SPIX4_BIN_READY}
