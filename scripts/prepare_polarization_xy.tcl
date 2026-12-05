# 在本脚本所在工作树中刷新新接口、计数型FIFO及调试探针，不访问硬件。
set root [file normalize [file join [file dirname [info script]] ..]]
file mkdir $root/_report/polarization_xy
set_param general.maxThreads 2
open_project $root/project_1.xpr
set_property IP_REPO_PATHS [list $root/uisrc/03_ip $root/ip_repo] [current_project]
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
update_ip_catalog
set bd [get_files $root/project_1.srcs/sources_1/bd/system/system.bd]
open_bd_design $bd
upgrade_ip [get_ips system_axi_lite_reg_0_0]
upgrade_ip [get_ips system_ui_FDMA_0_0]
set_property LEFT 895 [get_bd_ports session_response_0]
if {[llength [get_bd_ports -quiet capture_data_mode_0]] == 0} {
    create_bd_port -dir O -from 31 -to 0 capture_data_mode_0
    connect_bd_net [get_bd_pins axi_lite_reg_0/capture_data_mode] [get_bd_ports capture_data_mode_0]
}
if {[llength [get_bd_ports -quiet O_fdma_werror_0]] == 0} {
    create_bd_port -dir O O_fdma_werror_0
    connect_bd_net [get_bd_pins ui_FDMA_0/O_fdma_werror] [get_bd_ports O_fdma_werror_0]
}
validate_bd_design
save_bd_design
make_wrapper -files $bd -top
set fifo [get_ips fifo_256x512]
set_property -dict [list CONFIG.Write_Data_Count true CONFIG.Write_Data_Count_Width 9 \
    CONFIG.Read_Data_Count true CONFIG.Read_Data_Count_Width 9] $fifo
set_property -dict [list CONFIG.C_NUM_OF_PROBES 4 CONFIG.C_PROBE3_WIDTH 32] [get_ips ila_fdma]
generate_target all $fifo
generate_target all $bd
generate_target all [get_ips ila_fdma]
update_compile_order -fileset sources_1
report_ip_status -file $root/_report/polarization_xy/ip_status.txt
puts "PASS polarization project interfaces and regenerated IP"
close_project
exit 0
