set report_root [file dirname [file normalize [info script]]]
foreach spi_hierarchy {ui_ad9694_config/ui_spi_tx_inst ui_lmk04828_config/ui_spi_tx_inst} {
    set spi_source_clock [get_clocks -of_objects [get_pins ${spi_hierarchy}/spi_clk_reg/C]]
    if {[llength $spi_source_clock] != 1 || abs([get_property PERIOD $spi_source_clock] - 10.0) > 0.001} {
        error "SPI constraint requires a single 100 MHz source clock: $spi_hierarchy"
    }
}
set spi_outputs [get_ports {AD9694_SPI_CS AD9694_SPI_SDIO LMK04828_SPI_CS LMK04828_SPI_SDIO}]
report_timing -delay_type min_max -max_paths 8 -to $spi_outputs -file [file join $report_root linked_spi_timing.rpt]
set audit_file [open [file join $report_root linked_spi_audit.txt] w]
foreach delay_type {max min} {
    foreach port $spi_outputs {
        set path [get_timing_paths -delay_type $delay_type -to $port -max_paths 1]
        if {[llength $path] != 1} {error "SPI timing path missing for $port"}
        set requirement [get_property REQUIREMENT $path]
        if {$requirement eq ""} {error "SPI path is not timed: $port $delay_type"}
        puts $audit_file "$port $delay_type REQUIREMENT=$requirement SLACK=[get_property SLACK $path]"
        if {$delay_type eq "max" && abs($requirement - 50.0) > 0.01} {
            error "Unexpected SPI setup edge relation: $port $requirement"
        }
        if {$delay_type eq "min" && abs($requirement + 40.0) > 0.01} {
            error "Unexpected SPI hold edge relation: $port $requirement"
        }
    }
}
close $audit_file
report_cdc -details -file [file join $report_root linked_cdc.rpt]
puts {BUILD_STAGE:LINKED_SPI_AND_CDC_AUDITED}
source [file join $report_root audit_jesd_read.tcl]

# 先检查真实链接网表，严重 CDC 未清零时不继续耗时的优化/布局。
set linked_fp [open $report_root/linked_cdc.rpt r]
set linked_cdc [read $linked_fp]
close $linked_fp
if {[regexp -line {^CDC-[0-9]+[ \t]+Critical[ \t]+[1-9]} $linked_cdc]} {error "Critical CDC remains in linked full design"}
puts {BUILD_STAGE:LINKED_CDC_NO_CRITICAL}
