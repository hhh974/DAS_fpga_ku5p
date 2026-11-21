# ---------------------------------------------------------------------------
# integrate_ddr4_test.tcl
#
#   在 ddr4_test 工程里做三件事（方案 A：图案自检上板）：
#     1) 生成 fifo_256x512（独立时钟 / Block RAM / FWFT / 256bit x 512）
#     2) 把 uisrc/06_ddr4_capture 下的 5 个 RTL 加进 sources_1
#     3) 把顶层切换成 ddr4_polar_top（并打印切回方法）
#
#   用法（Vivado Tcl Console，在 ddr4_test 工程打开的状态下）：
#       source D:/vivado_project/H7_KU5P/uisrc/06_ddr4_capture/integrate_ddr4_test.tcl
#
#   回退：
#       set_property top ddr4_test_top [current_fileset]
# ---------------------------------------------------------------------------

set here "D:/vivado_project/H7_KU5P/uisrc/06_ddr4_capture"

if {[llength [get_projects -quiet]] == 0} {
    error "没有打开的工程，请先打开 ddr4_test.xpr"
}

# ---------------------------------------------------------------------------
# 1) FIFO IP（独立时钟 Block RAM，First Word Fall Through）
# ---------------------------------------------------------------------------
if {[llength [get_ips -quiet fifo_256x512]] == 0} {
    puts "\[1/3\] 生成 fifo_256x512 ..."
    create_ip -name fifo_generator -vendor xilinx.com -library ip \
              -module_name fifo_256x512
    set_property -dict [list \
        CONFIG.INTERFACE_TYPE        {Native} \
        CONFIG.Fifo_Implementation   {Independent_Clocks_Block_RAM} \
        CONFIG.Performance_Options   {First_Word_Fall_Through} \
        CONFIG.Input_Data_Width      {256} \
        CONFIG.Input_Depth           {512} \
        CONFIG.Output_Data_Width     {256} \
        CONFIG.Data_Count            {false} \
    ] [get_ips fifo_256x512]

    # 读回确认（如果哪项没设进去，这里会立刻看出来）
    set ip [get_ips fifo_256x512]
    foreach p {CONFIG.Fifo_Implementation CONFIG.Performance_Options \
               CONFIG.Input_Data_Width CONFIG.Input_Depth CONFIG.Output_Data_Width} {
        puts "        $p = [get_property $p $ip]"
    }
} else {
    puts "\[1/3\] fifo_256x512 已存在，跳过"
}

# ---------------------------------------------------------------------------
# 2) 加入 RTL
# ---------------------------------------------------------------------------
puts "\[2/3\] 加入 RTL ..."
set new_srcs [list \
    "$here/polar_pat_gen.v" \
    "$here/polar_capture.v" \
    "$here/frame_wr_verify.v" \
    "$here/polar_capture_top.v" \
    "$here/ddr4_polar_top.v" \
]
foreach f $new_srcs {
    if {[llength [get_files -quiet $f]] == 0} {
        add_files -norecurse $f
        puts "        + [file tail $f]"
    } else {
        puts "        = [file tail $f] (已存在)"
    }
}
update_compile_order -fileset sources_1

# ---------------------------------------------------------------------------
# 3) 切顶层
# ---------------------------------------------------------------------------
puts "\[3/3\] 顶层: [get_property top [current_fileset]] -> ddr4_polar_top"
set_property top ddr4_polar_top [current_fileset]
update_compile_order -fileset sources_1

puts ""
puts "=================================================================="
puts " 完成。下一步："
puts "   reset_run synth_1"
puts "   launch_runs synth_1 -jobs 2 ; wait_on_run synth_1"
puts "   launch_runs impl_1 -jobs 2 ; wait_on_run impl_1 -to_step write_bitstream"
puts ""
puts " 上板观察："
puts "   LED 常亮       = 校准完成 + 校验通过"
puts "   LED 快闪       = 校验失败(st_chk_bad != 0)"
puts "   LED 慢闪       = DDR4 还没校准完"
puts "   ILA 触发: chk_bad_any==1 或 win_en 上升沿"
puts "          probe0[12:0] = {chk_bad_any,chk_err_any,win_en,err_short_any,err_drop_any,frame_wr_cnt[7:0]}"
puts "          probe1[79:0] = {first_err_idx,first_err_exp[31:0],first_err_got[31:0]}"
puts ""
puts " 想换回原来的图案测试："
puts "   set_property top ddr4_test_top \[current_fileset\]"
puts "=================================================================="
