# 在独立副本中构建最新 D 盘工程；保留活动工程、旧 bit 和原有 GUI 修改。
set report_root [file dirname [file normalize [info script]]]
set build_root D:/vbuild/H7_20261203_cdc
set_param general.maxThreads 2
set_param chipscope.maxJobs 1
if {[catch {
    puts {BUILD_STAGE:OPEN_ISOLATED_PROJECT}
    open_project $build_root/project_1.xpr
    if {[get_property PART [current_project]] ne "xcku5p-ffvb676-2-i"} {error "Unexpected FPGA part"}
    if {[get_property TOP [get_filesets sources_1]] ne "top"} {error "Unexpected top"}
    set_property IP_REPO_PATHS [list $build_root/uisrc/03_ip $build_root/ip_repo] [current_project]
    update_ip_catalog
    set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
    foreach file_name {CDC_ASYNC.xdc IO_TIMING.xdc} {
        set xdc_file [get_files $build_root/uisrc/04_pin/$file_name]
        if {[llength $xdc_file] != 1} {error "Missing $file_name"}
        set_property PROCESSING_ORDER LATE $xdc_file
    }
    set_property USED_IN_SYNTHESIS false [get_files $build_root/uisrc/04_pin/IO_TIMING.xdc]
    # SPI x4 配置影响专用配置引脚的保留方式，在实现前加载。
    if {[llength [get_files -quiet $report_root/FLASH_SPIX4.xdc]] == 0} {add_files -fileset constrs_1 -norecurse $report_root/FLASH_SPIX4.xdc}
    if {[lsearch -exact [get_property VERILOG_DEFINE [get_filesets sources_1]] WITH_ADC_ILA] < 0} {error "ADC ILA macro is missing"}
    set bd_file [get_files $build_root/project_1.srcs/sources_1/bd/system/system.bd]
    open_bd_design $bd_file
    validate_bd_design
    # BD/IP 源码与已完成的 b4 构建完全一致，保留其已生成输出；本次只增加顶层复位寄存模块。
    update_compile_order -fileset sources_1
    set fp [open $report_root/project_preflight.txt w]
    puts $fp "PART=[get_property PART [current_project]] TOP=[get_property TOP [get_filesets sources_1]]"
    foreach src [get_files -compile_order sources -used_in synthesis] {
        puts $fp "SOURCE=$src"
        if {[string match -nocase {D:/vivado_project/H7_KU5P/*} $src]} {
            close $fp
            error "Build source still references active project: $src"
        }
    }
    foreach ip_run [get_runs *_synth_1] {
        set ip_status [get_property STATUS $ip_run]
        puts $fp "IP_RUN=$ip_run STATUS=$ip_status NEEDS_REFRESH=[get_property NEEDS_REFRESH $ip_run]"
    }
    close $fp
    # 会话端口是当前硬件合同，强制重建自定义寄存器IP后检查真实DCP。
    puts {BUILD_STAGE:VERIFY_PREVIOUSLY_REBUILT_SESSION_REGISTER_IP}
    if {![regexp -nocase {complete|cached} [get_property STATUS [get_runs system_axi_lite_reg_0_0_synth_1]]]} {
        launch_runs system_axi_lite_reg_0_0_synth_1 -jobs 1
        wait_on_run system_axi_lite_reg_0_0_synth_1
    }
    open_run system_axi_lite_reg_0_0_synth_1
    foreach port_pattern {capture_raw_adc session_request session_busy session_payload* session_response*} {
        if {[llength [get_ports -quiet $port_pattern]] == 0} {error "Stale register IP checkpoint: $port_pattern"}
    }
    set port_file [open $report_root/register_ip_ports.txt w]
    puts $port_file [get_ports]
    close $port_file
    close_design
    puts {BUILD_STAGE:REGISTER_SESSION_PORTS_CONFIRMED}
    set stale_runs {}
    foreach ip_run [get_runs *_synth_1] {
        if {![regexp -nocase {complete|cached} [get_property STATUS $ip_run]] || [get_property NEEDS_REFRESH $ip_run]} {
            lappend stale_runs $ip_run
        }
    }
    if {[llength $stale_runs] > 0} {
        puts "BUILD_STAGE:REFRESH_IP_RUNS=$stale_runs"
        reset_run $stale_runs
        launch_runs $stale_runs -jobs 1
        foreach ip_run $stale_runs {wait_on_run $ip_run}
        foreach ip_run $stale_runs {
            if {![regexp -nocase {complete|cached} [get_property STATUS $ip_run]]} {error "IP synthesis failed: $ip_run"}
        }
    }
    foreach run_name {synth_1 impl_1} {
        set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs $run_name]
        set_property INCREMENTAL_CHECKPOINT {} [get_runs $run_name]
    }
    set_property STEPS.SYNTH_DESIGN.TCL.POST $report_root/post_synth_audit.tcl [get_runs synth_1]
    set_property STEPS.INIT_DESIGN.TCL.PRE $report_root/impl_limits.tcl [get_runs impl_1]
    set_property STEPS.OPT_DESIGN.TCL.PRE $report_root/audit_linked_io.tcl [get_runs impl_1]
    set_property STEPS.ROUTE_DESIGN.TCL.POST $report_root/export_latest.tcl [get_runs impl_1]
    set_property STEPS.WRITE_BITSTREAM.TCL.POST {} [get_runs impl_1]
    # 旧版 routed checkpoint 仅作为布线参考，源网表始终由本次完整顶层综合产生。
    set_property INCREMENTAL_CHECKPOINT {D:/vivado_project/H7_KU5P/_report/bitstream_pcie_led_20261124/output/H7_DAS_pcie_led_20261124_spi4_routed.dcp} [get_runs impl_1]
    puts {BUILD_STAGE:TOP_SYNTHESIS}
    reset_run synth_1
    launch_runs synth_1 -jobs 1
    wait_on_run synth_1
    if {![string match {*Complete*} [get_property STATUS [get_runs synth_1]]]} {error "Top synthesis failed"}
    puts {BUILD_STAGE:IMPLEMENTATION}
    launch_runs impl_1 -to_step route_design -jobs 1
    wait_on_run impl_1
    if {![string match {*Complete*} [get_property STATUS [get_runs impl_1]]]} {error "Implementation/export failed"}
    if {![file isfile $report_root/output/BUILD_COMPLETE.ok]} {error "Artifact export did not finish"}
    close_project
    puts {BUILD_STAGE:ALL_ARTIFACTS_COMPLETE}
} failure]} {
    puts stderr "BUILD_FAILED:$failure"
    puts stderr $::errorInfo
    exit 1
}
exit 0
