# 仅从本次已布线的完整设计导出配套位流；任何硬门槛失败时不写 BIT。
set report_root $::env(H7_XY_REPORT_DIR)
set build_output $report_root/output
set build_name H7_DAS_RAW_XY_20261205
file mkdir $build_output
# 续跑失败时不能留下上一轮的成功标记，旧标记保留用于追溯。
if {[file exists $build_output/BUILD_COMPLETE.ok]} {
    file rename -force $build_output/BUILD_COMPLETE.ok $build_output/BUILD_COMPLETE.previous
}
puts {BUILD_STAGE:POST_ROUTE_AUDIT}
write_checkpoint -force $build_output/${build_name}_routed.dcp
report_route_status -file $report_root/post_route_status.rpt
if {![report_route_status -boolean_check ROUTED_FULLY]} {error "Design is not fully routed"}
set blackboxes [get_cells -hier -quiet -filter {IS_BLACKBOX == 1}]
set fp [open $report_root/post_route_blackboxes.txt w]
puts $fp $blackboxes
close $fp
if {[llength $blackboxes]} {error "Unresolved post-route blackboxes"}
report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -file $report_root/post_route_timing.rpt
report_timing -delay_type max -max_paths 30 -file $report_root/post_route_setup_paths.rpt
report_timing -delay_type min -max_paths 30 -file $report_root/post_route_hold_paths.rpt
report_bus_skew -file $report_root/post_route_bus_skew.rpt
report_drc -file $report_root/post_route_drc.rpt
report_methodology -file $report_root/post_route_methodology.rpt
# 原生 methodology 曾对 PCIe watchdog 的同步 R 端报告 TIMING-16。
# 从同一已布线设计逐端点回读有效 setup/hold 路径，保留完整时钟展开证据。
set watchdog_pins [get_pins -hier -regexp {^system_i/system_i/xdma_0/inst/pcie4_ip_i/inst/read_rcvd_watchDog_cnt_reg\[[0-9]+\]/R$}]
if {[llength $watchdog_pins] != 19} {error "Unexpected PCIe watchdog endpoint inventory"}
set fp [open $report_root/post_route_pcie_watchdog_audit.txt w]
puts $fp "ENDPOINT_COUNT=[llength $watchdog_pins]"
foreach type {max min} {
    report_timing -delay_type $type -to $watchdog_pins -max_paths 100 -nworst 4 -path_type full_clock_expanded -input_pins -file $report_root/post_route_pcie_watchdog_${type}.rpt
    set paths [get_timing_paths -delay_type $type -to $watchdog_pins -max_paths 100 -nworst 4]
    if {![llength $paths]} {error "No PCIe watchdog $type timing paths"}
    foreach path $paths {
        set slack [get_property SLACK $path]
        puts $fp "$type ENDPOINT=[get_property ENDPOINT_PIN $path] SLACK=$slack"
        if {$slack < 0} {error "Failing PCIe watchdog $type timing"}
    }
}
close $fp
report_cdc -details -file $report_root/post_route_cdc.rpt
report_io -file $report_root/post_route_io.rpt
report_clocks -file $report_root/post_route_clocks.rpt
check_timing -verbose -file $report_root/post_route_check_timing.rpt
report_clock_interaction -file $report_root/post_route_clock_interaction.rpt
report_utilization -hierarchical -file $report_root/post_route_utilization.rpt
set clock_buffers [get_cells -hier -filter {REF_NAME =~ BUFG*}]
set clock_outputs [get_pins -of_objects $clock_buffers -filter {REF_PIN_NAME == O}]
set clock_nets [get_nets -segments -top_net_of_hierarchical_group -of_objects $clock_outputs]
if {![llength $clock_nets]} {error "No global clock nets"}
set fp [open $report_root/post_route_clock_net_audit.txt w]
foreach net $clock_nets {
    set status [get_property ROUTE_STATUS $net]
    puts $fp "$net ROUTE_STATUS=$status"
    if {$status ni {ROUTED INTRASITE NOLOADS}} {error "Incomplete clock route: $net"}
}
close $fp
foreach name {timing drc methodology cdc bus_skew} {
    set fp [open $report_root/post_route_${name}.rpt r]
    set text [read $fp]
    close $fp
    if {$name eq "timing" && ![string match {*All user specified timing constraints are met.*} $text]} {error "Timing constraints not met"}
    if {$name in {drc methodology} && [regexp {\|[ \t]*(Error|Critical Warning)[ \t]*\|} $text]} {error "Blocking $name check"}
    if {$name eq "cdc" && [regexp -line {^CDC-[0-9]+[ \t]+Critical[ \t]+[1-9]} $text]} {error "Critical CDC"}
    if {$name eq "bus_skew" && [string match {*VIOLATED*} $text]} {error "Bus skew violation"}
}
foreach type {max min} {
    set path [get_timing_paths -delay_type $type -max_paths 1]
    if {![llength $path] || [get_property SLACK $path] < 0} {error "Missing or failing $type timing path"}
}
# 板外 SYSREF/SYNC 的实测延迟仍是独立验收；内部时序覆盖不能有缺口。
set fp [open $report_root/post_route_check_timing.rpt r]
set coverage_text [read $fp]
close $fp
foreach check {no_clock constant_clock pulse_width_clock unconstrained_internal_endpoints multiple_clock generated_clocks loops partial_input_delay partial_output_delay latch_loops} {
    set pattern [format {checking %s \(([0-9]+)\)} $check]
    if {![regexp $pattern $coverage_text whole count] || $count != 0} {error "Timing coverage failed: $check"}
}
foreach core {ila_data u_ila_ddr4} {
    if {[llength [get_debug_cores -quiet $core]] != 1} {error "Missing expected ILA: $core"}
}
set fp [open $build_output/design_properties.txt w]
foreach name {PART CFGBVS CONFIG_VOLTAGE CONFIG_MODE BITSTREAM.GENERAL.COMPRESS BITSTREAM.CONFIG.CONFIGRATE BITSTREAM.CONFIG.SPI_BUSWIDTH BITSTREAM.CONFIG.SPI_FALL_EDGE} {
    puts $fp "$name=[get_property $name [current_design]]"
}
close $fp
set fp [open $build_output/debug_cores.txt w]
foreach core [get_debug_cores] {
    puts $fp "CORE=$core"
    # IP_CACHE_ID 等配置属性仅在综合视图可读；布线视图只取配对核验所需的名称和 UUID。
    foreach name {NAME UUID} {puts $fp "$name=[get_property $name $core]"}
}
close $fp
write_debug_probes -no_partial_ltxfile -force $build_output/${build_name}.ltx
write_bitstream -force $build_output/${build_name}.bit
set fp [open $build_output/BUILD_COMPLETE.ok w]
puts $fp "BIT=$build_output/${build_name}.bit"
puts $fp "LTX=$build_output/${build_name}.ltx"
close $fp
puts {PASS routed timing, CDC, DRC and bitstream export}
