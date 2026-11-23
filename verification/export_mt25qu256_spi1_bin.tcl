# MT25QU256ABA1EW9-0SIT: 256 Mbit / 32 MiB, single SPI flash.
# Preserve the original bit's SPI_BUSWIDTH=1. No design or hardware is opened.
# Usage: vivado -mode batch -source export_mt25qu256_spi1_bin.tcl \
#          -tclargs <existing.bit> <new.bin>
if {[catch {
    if {$argc != 2} {error {Expected two arguments: existing.bit new.bin}}
    set bit_file [file normalize [lindex $argv 0]]
    set bin_file [file normalize [lindex $argv 1]]
    if {![file isfile $bit_file]} {error "Missing bitstream: $bit_file"}
    if {[string tolower [file extension $bin_file]] ne ".bin"} {error {Output must end with .bin}}
    if {[file exists $bin_file]} {error "Refusing to overwrite existing output: $bin_file"}

    set cfgmem_name mt25qu256-spi-x1_x2_x4
    set cfgmem_parts [get_cfgmem_parts -quiet $cfgmem_name]
    if {[llength $cfgmem_parts] == 0} {error "Missing Vivado configuration memory part: $cfgmem_name"}
    foreach cfgmem_part $cfgmem_parts {
        if {[get_property NAME $cfgmem_part] ne $cfgmem_name ||
            [get_property MEM_DENSITY $cfgmem_part] != 256 ||
            [get_property NUM_CFG_FILES $cfgmem_part] != 1 ||
            [lsearch -exact [get_property COMPATIBLE_PARTS $cfgmem_part] kintexuplus] < 0} {
            error "Unexpected configuration memory properties: $cfgmem_part"
        }
    }
    file mkdir [file dirname $bin_file]
    puts "FLASH_PART=$cfgmem_name"
    puts {FLASH_CAPACITY_MBYTES=32 INTERFACE=SPIx1 START_ADDRESS=0x00000000}
    write_cfgmem -format BIN -size 32 -interface SPIx1 \
        -loadbit [list up 0x00000000 $bit_file] $bin_file
    if {![file isfile $bin_file] || [file size $bin_file] <= 0} {error {BIN export is empty}}
    puts "FLASH_BIN_COMPLETE=$bin_file"
} flash_error]} {
    puts stderr "FLASH_BIN_FAILED:$flash_error"
    puts stderr $::errorInfo
    exit 1
}
exit 0
