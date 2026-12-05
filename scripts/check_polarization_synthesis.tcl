# 工程RTL展开与FIFO综合网表；不生成bitstream、不访问硬件。模块综合使用独立脚本。
set root [file normalize [file join [file dirname [info script]] ..]]
set report $root/_report/polarization_xy/synthesis
file mkdir $report
# 临时切换 OOC 模式会重排 XPR 的运行配置；检查结束后恢复原工程文本。
set project_file $root/project_1.xpr
set project_channel [open $project_file rb]
set saved_project_text [read $project_channel]
close $project_channel
set_param general.maxThreads 2
open_project $root/project_1.xpr
set_property IP_REPO_PATHS [list $root/uisrc/03_ip $root/ip_repo] [current_project]
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
update_ip_catalog
generate_target all [get_files $root/project_1.srcs/sources_1/bd/system/system.bd]
foreach ip [get_ips] {
    # BD子IP由父设计生成，不能逐个直接generate_target。
    set ip_file [file normalize [get_property IP_FILE $ip]]
    if {[string match -nocase "$root/project_1.srcs/sources_1/ip/*" $ip_file]} {
        generate_target all $ip
    }
}
update_compile_order -fileset sources_1
create_ip_run [get_ips fifo_256x512]
if {[get_property NEEDS_REFRESH [get_runs fifo_256x512_synth_1]]} {
    reset_run fifo_256x512_synth_1
}
if {![string match "*Complete*" [get_property STATUS [get_runs fifo_256x512_synth_1]]]} {
    launch_runs fifo_256x512_synth_1 -jobs 1
    wait_on_run fifo_256x512_synth_1
}
if {![string match "*Complete*" [get_property STATUS [get_runs fifo_256x512_synth_1]]]} {
    error "FIFO synthesis failed"
}
set fifo_netlist $root/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v
set fifo_checkpoint $root/project_1.runs/fifo_256x512_synth_1/fifo_256x512.dcp
if {![file exists $fifo_netlist] || [file mtime $fifo_netlist] < [file mtime $fifo_checkpoint]} {
    open_run fifo_256x512_synth_1
    write_verilog -force -mode funcsim $fifo_netlist
    close_design
}
puts "PASS synthesized FIFO simulation netlist"

# 新工作树没有其它OOC网表；本次检查临时读取厂商实际RTL，结束后恢复工程综合模式。
# FIFO已有独立综合结果；其余IP不以不存在的DCP/stub冒充已展开。
set saved_ip_modes {}
foreach ip [get_ips] {
    set ip_file [file normalize [get_property IP_FILE $ip]]
    if {[string match -nocase "$root/project_1.srcs/sources_1/ip/*" $ip_file] && $ip ne "fifo_256x512"} {
        set file_object [get_files $ip_file]
        lappend saved_ip_modes [list $file_object [get_property GENERATE_SYNTH_CHECKPOINT $file_object] $ip]
        set_property GENERATE_SYNTH_CHECKPOINT false $file_object
    }
}
set bd_file [get_files $root/project_1.srcs/sources_1/bd/system/system.bd]
set saved_bd_mode [get_property SYNTH_CHECKPOINT_MODE $bd_file]
set_property SYNTH_CHECKPOINT_MODE None $bd_file
set check_failed [catch {
generate_target all $bd_file
foreach pair $saved_ip_modes {
    generate_target all [get_ips [lindex $pair 2]]
}
current_run -synthesis [get_runs synth_1]
current_run -implementation [get_runs impl_1]
update_compile_order -fileset sources_1
set sources_log [open $report/compile_order.txt w]
foreach source_file [get_files -compile_order sources -used_in synthesis] {
    puts $sources_log $source_file
}
close $sources_log
# 顶层没有该模块参数；防止旧的逐模块验证把它遗留到工程源集。
set_property GENERIC {} [get_filesets sources_1]
synth_design -rtl -rtl_skip_ip -rtl_skip_constraints -name polarization_rtl -top top -part xcku5p-ffvb676-2-i
puts "PASS complete project RTL elaboration (vendor RTL; synthesized FIFO boundary)"
close_design
} check_message check_options]
catch {close_design}
foreach pair $saved_ip_modes {
    set_property GENERATE_SYNTH_CHECKPOINT [lindex $pair 1] [lindex $pair 0]
}
set_property SYNTH_CHECKPOINT_MODE $saved_bd_mode $bd_file
set_property top top [get_filesets sources_1]
close_project
set project_channel [open $project_file wb]
puts -nonewline $project_channel $saved_project_text
close $project_channel
if {$check_failed} {return -options $check_options $check_message}
puts "PASS polarization project checks"
exit 0
