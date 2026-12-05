# 改动RTL的最小依赖综合；独立内存工程，不载入板级引脚/时序约束，也不改活动XPR。
set root [file normalize [file join [file dirname [info script]] ..]]
set report $root/_report/polarization_xy/module_synthesis
file mkdir $report
set_param general.maxThreads 2
create_project -in_memory -part xcku5p-ffvb676-2-i
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
foreach module_name {capture_window_config capture_session_control window_capture_writer fdma_frame_wr fdma_write_arbiter capture_ring_manager} {
    read_verilog $root/uisrc/06_ddr4_capture/${module_name}.v
}
read_verilog $root/uisrc/01_rtl/jesd_rx_unpack.v
read_verilog $root/uisrc/03_ip/ui_FDMA/ui_FDMA.v
read_verilog $root/ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg.v
read_verilog $root/ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg_slave_lite_v1_0_S00_AXI.v
read_ip $root/project_1.srcs/sources_1/ip/fifo_256x512_1/fifo_256x512.xci
set fifo_constraints [get_files -of_objects [get_files $root/project_1.srcs/sources_1/ip/fifo_256x512_1/fifo_256x512.xci] -filter {FILE_TYPE == XDC}]
foreach module_name {capture_window_config capture_session_control window_capture_writer ui_FDMA axi_lite_reg} {
    set_property GENERIC {} [get_filesets sources_1]
    # 只有采集写入器实例化FIFO；其它模块不加载不存在实例的约束。
    if {[llength $fifo_constraints]} {
        set_property IS_ENABLED [expr {$module_name eq "window_capture_writer"}] $fifo_constraints
    }
    if {$module_name eq "capture_window_config" || $module_name eq "capture_session_control"} {
        synth_design -top $module_name -mode out_of_context -part xcku5p-ffvb676-2-i -generic EXTENDED_CONFIG=1
    } else {
        synth_design -top $module_name -mode out_of_context -part xcku5p-ffvb676-2-i
    }
    report_utilization -file $report/${module_name}_utilization.rpt
    write_checkpoint -force $report/${module_name}.dcp
    puts "PASS isolated module synthesis $module_name"
    close_design
}
close_project
puts "PASS isolated polarization module synthesis"
exit 0
