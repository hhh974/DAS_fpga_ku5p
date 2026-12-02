set report_root [file dirname [file normalize [info script]]]
set fifo_root D:/vbuild/H7_20261202_d4/project_1.gen/sources_1/ip/fifo_256x512
set_param general.maxThreads 2
foreach fixed {0 1} {
    create_project -in_memory -part xcku5p-ffvb676-2-i
    read_ip D:/vbuild/H7_20261202_d4/project_1.srcs/sources_1/ip/fifo_256x512_1/fifo_256x512.xci
    read_verilog $report_root/stage/uisrc/06_ddr4_capture/capture_adc_reset.v
    read_verilog $report_root/reset_cdc_probe.v
    synth_design -top reset_cdc_probe -part xcku5p-ffvb676-2-i -mode out_of_context -flatten_hierarchy none -generic REGISTERED=$fixed
    if {[llength [get_cells -quiet -hier -filter {IS_BLACKBOX == 1}]] != 0} {error "Unlinked black boxes remain in reset probe"}
    create_clock -name adc_clock -period 4.000 [get_ports clk_adc]
    create_clock -name ui_clock -period 3.001 [get_ports ui_clk]
    set_max_delay -datapath_only 4.000 -from [get_clocks adc_clock] -to [get_clocks ui_clock]
    set_max_delay -datapath_only 4.000 -from [get_clocks ui_clock] -to [get_clocks adc_clock]
    report_cdc -details -file $report_root/reset_cdc_${fixed}.rpt
    write_checkpoint -force $report_root/reset_cdc_${fixed}.dcp
    close_project
}
set source_file [open $report_root/reset_cdc_0.rpt r]
set baseline [read $source_file]
close $source_file
set source_file [open $report_root/reset_cdc_1.rpt r]
set fixed_text [read $source_file]
close $source_file
if {![regexp -line {^CDC-10[ \t]+Critical[ \t]+[1-9]} $baseline]} {error "Probe did not reproduce baseline CDC-10"}
if {[regexp -line {^CDC-[0-9]+[ \t]+Critical[ \t]+[1-9]} $fixed_text]} {error "Critical CDC remains in fixed reset probe"}
puts {PASS real-FIFO linked CDC probe: baseline CDC-10 reproduced; fixed reset has no Critical CDC}
exit 0
