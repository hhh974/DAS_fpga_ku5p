# 双偏振工程的完整综合、实现和位流导出。默认依次执行，可用 synth/impl/export 续跑。
# 用法：vivado -mode batch -source scripts/build_polarization_bitstream.tcl -tclargs all <报告目录>
set root [file normalize [file join [file dirname [info script]] ..]]
set stage all
if {$argc > 0} {set stage [lindex $argv 0]}
if {$stage ni {all synth impl export}} {error "Expected all, synth, impl or export"}
set report_root $root/_report/polarization_xy_full/attempt_1
if {$argc > 1} {set report_root [file normalize [lindex $argv 1]]}
file mkdir $report_root
set ::env(H7_XY_REPORT_DIR) $report_root
set_param general.maxThreads 2
set_param chipscope.maxJobs 1
if {![file exists $report_root/project_before_build.xpr]} {
    file copy $root/project_1.xpr $report_root/project_before_build.xpr
}
if {[catch {
    puts "BUILD_STAGE:OPEN_PROJECT $root"
    open_project $root/project_1.xpr
    if {[get_property PART [current_project]] ne "xcku5p-ffvb676-2-i"} {error "Unexpected part"}
    if {[get_property TOP [get_filesets sources_1]] ne "top"} {error "Unexpected top"}
    set_property GENERIC {} [get_filesets sources_1]
    set_property IP_REPO_PATHS [list $root/uisrc/03_ip $root/ip_repo] [current_project]
    set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
    update_ip_catalog
    foreach name {CDC_ASYNC.xdc IO_TIMING.xdc} {
        set_property PROCESSING_ORDER LATE [get_files $root/uisrc/04_pin/$name]
    }
    set_property USED_IN_SYNTHESIS false [get_files $root/uisrc/04_pin/IO_TIMING.xdc]
    set flash_xdc $root/uisrc/04_pin/FLASH_SPIX4.xdc
    if {![llength [get_files -quiet $flash_xdc]]} {add_files -fileset constrs_1 -norecurse $flash_xdc}
    if {[lsearch -exact [get_property VERILOG_DEFINE [get_filesets sources_1]] WITH_ADC_ILA] < 0} {error "ADC ILA define missing"}
    foreach hook {polarization_build_limits.tcl polarization_linked_audit.tcl} {
        if {![llength [get_files -quiet $root/scripts/$hook]]} {
            add_files -fileset utils_1 -norecurse $root/scripts/$hook
        }
    }
    foreach run {synth_1 impl_1} {
        set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs $run]
        set_property INCREMENTAL_CHECKPOINT {} [get_runs $run]
    }
    set_property STEPS.SYNTH_DESIGN.TCL.PRE $root/scripts/polarization_build_limits.tcl [get_runs synth_1]
    set_property STEPS.INIT_DESIGN.TCL.PRE $root/scripts/polarization_build_limits.tcl [get_runs impl_1]
    set_property STEPS.OPT_DESIGN.TCL.PRE $root/scripts/polarization_linked_audit.tcl [get_runs impl_1]
    set_property STEPS.ROUTE_DESIGN.TCL.POST {} [get_runs impl_1]
    set_property STEPS.WRITE_BITSTREAM.TCL.POST {} [get_runs impl_1]
    if {$stage in {all synth}} {
        puts {BUILD_STAGE:GENERATE_IP}
        set bd [get_files $root/project_1.srcs/sources_1/bd/system/system.bd]
        open_bd_design $bd
        validate_bd_design
        generate_target all $bd
        create_ip_run $bd
        foreach ip [get_ips] {
            set ip_file [file normalize [get_property IP_FILE $ip]]
            if {[string match -nocase "$root/project_1.srcs/sources_1/ip/*" $ip_file]} {
                generate_target all $ip
                create_ip_run $ip
            }
        }
        update_compile_order -fileset sources_1
        set fp [open $report_root/compile_order.txt w]
        foreach source [get_files -compile_order sources -used_in synthesis] {puts $fp $source}
        close $fp
        set pending {}
        foreach run [get_runs *_synth_1] {
            set_property STEPS.SYNTH_DESIGN.TCL.PRE $root/scripts/polarization_build_limits.tcl $run
            if {![regexp -nocase {complete|cached} [get_property STATUS $run]] || [get_property NEEDS_REFRESH $run]} {
                lappend pending $run
            }
        }
        if {[llength $pending]} {
            puts "BUILD_STAGE:IP_SYNTHESIS $pending"
            reset_run $pending
            launch_runs $pending -jobs 1
            foreach run $pending {
                wait_on_run $run
                if {![regexp -nocase {complete|cached} [get_property STATUS $run]]} {error "IP synthesis failed: $run"}
            }
        }
        puts {BUILD_STAGE:TOP_SYNTHESIS}
        reset_run synth_1
        launch_runs synth_1 -jobs 1
        wait_on_run synth_1
        if {![string match {*Complete*} [get_property STATUS [get_runs synth_1]]]} {error "Top synthesis failed"}
        puts {PASS complete top synthesis}
    }
    if {$stage in {all impl}} {
        puts {BUILD_STAGE:IMPLEMENTATION}
        set impl_run [get_runs impl_1]
        set impl_directory [get_property DIRECTORY $impl_run]
        puts "IMPLEMENTATION_STATUS:[get_property STATUS $impl_run] REFRESH=[get_property NEEDS_REFRESH $impl_run]"
        # 修改 hook 后 STATUS 可能只显示过期，仍须识别并清理先前的失败步骤。
        if {[regexp -nocase {error|failed} [get_property STATUS $impl_run]] ||
            [get_property NEEDS_REFRESH $impl_run] || [file exists $impl_directory/.vivado.error.rst]} {
            set archive $report_root/impl_reset_[clock format [clock seconds] -format %Y%m%d_%H%M%S]
            file mkdir $archive
            foreach name {runme.log top.tcl top.vdi vivado.jou .vivado.error.rst} {
                if {[file exists $impl_directory/$name]} {file copy -force $impl_directory/$name $archive/$name}
            }
            reset_run impl_1
        }
        launch_runs impl_1 -to_step route_design -jobs 1
        wait_on_run impl_1
        if {![string match {*Complete*} [get_property STATUS [get_runs impl_1]]]} {error "Implementation failed"}
        puts {PASS complete implementation}
    }
    if {$stage in {all export}} {
        open_run impl_1
        source $root/scripts/polarization_route_export.tcl
        close_design
    }
    close_project
    puts "PASS polarization build stage $stage"
} failure]} {
    puts stderr "BUILD_FAILED:$failure"
    puts stderr $::errorInfo
    catch {close_project}
    exit 1
}
exit 0
