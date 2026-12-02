# 历史 JESD 只写配置，读启动信号未由顶层驱动；记录真实链接网表的 ARVALID 驱动以便审查。
set read_report_root [file dirname [file normalize [info script]]]
set read_audit [open $read_report_root/linked_jesd_read_control.txt w]
set read_pins [get_pins -quiet {jesd204b_interface_inst/jesd204c_rx_inst/s_axi_arvalid}]
puts $read_audit "ARVALID_PIN_COUNT=[llength $read_pins]"
foreach read_pin $read_pins {
    set read_nets [get_nets -segments -of_objects $read_pin]
    foreach driver [get_pins -leaf -of_objects $read_nets -filter {DIRECTION == OUT}] {
        foreach driver_cell [get_cells -of_objects $driver] {
            puts $read_audit "PIN=$read_pin DRIVER=$driver REF=[get_property REF_NAME $driver_cell]"
        }
    }
}
close $read_audit
puts {BUILD_STAGE:JESD_READ_CONTROL_RECORDED}
