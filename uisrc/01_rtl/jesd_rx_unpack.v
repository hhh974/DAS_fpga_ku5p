/*******************************MILIANKE*******************************
* Company : MiLianKe Electronic Technology Co., Ltd.
* WebSite:https://www.milianke.com
* TechWeb:https://www.uisrc.com
* Module Name: jesd_rx_unpack
* File Name  : jesd_rx_unpack.v
* Description: JESD204B 接收数据拆分
*              由 top.v 原 372~412 行原样搬出，数据通路逐位、逐拍一致。
*
* 数据映射（rx_tdata = 2 x 64bit link，每个 16bit 字内高低字节交换后取高 14 位）：
*   link0 : [ 7: 0] -> cha_sample0_t   [23:16] -> cha_sample1_t
*           [39:32] -> chb_sample0_t   [55:48] -> chb_sample1_t
*   link1 : [ 7: 0] -> chc_sample0_t   [23:16] -> chc_sample1_t
*           [39:32] -> chd_sample0_t   [55:48] -> chd_sample1_t
*
* 时序：glblclk = 250 MHz，一拍 2 个采样点（500 MSPS）。
*       I_rx_tdata --(1拍)--> *_t[15:0] --(1拍)--> O_*_sx[13:0]
*       即 O_data_valid 与样点同延迟，均为 2 拍。
*
* 注意：
*   1) sample0 / sample1 是“同一个 250 MHz 时钟内的两个连续采样点”，
*      相位相差 1/500 MHz = 2 ns，sample0 在前、sample1 在后。
*      （顺序搞反会在 fs/2 - fin 处出现镜像，之前调试时踩过这个坑）
*   2) 本模块没有复位，和原代码一致：上电后寄存器为 X，链路建立后自然被覆盖。
*   3) 位宽固定 14 bit（AD9694 是 14bit 器件），未做参数化。
*********************************************************************/
`timescale 1ns / 1ps

module jesd_rx_unpack
(
    input  wire            I_clk          ,  // glblclk，250 MHz
    input  wire [ 127: 0]  I_rx_tdata     ,  // 2 x 64bit link
    input  wire            I_rx_tvalid    ,  // 只用于产生 O_data_valid，不参与数据通路

    output wire            O_data_valid   ,  // 与样点同延迟（2 拍）

    output wire [ 13: 0]   O_cha_s0       ,
    output wire [ 13: 0]   O_cha_s1       ,
    output wire [ 13: 0]   O_chb_s0       ,
    output wire [ 13: 0]   O_chb_s1       ,
    output wire [ 13: 0]   O_chc_s0       ,
    output wire [ 13: 0]   O_chc_s1       ,
    output wire [ 13: 0]   O_chd_s0       ,
    output wire [ 13: 0]   O_chd_s1        ,
    input  wire [ 15: 0]   I_frame_error  , // PG242字节错误比对应rx_tdata早一拍
    output wire [ 15: 0]   O_sample_error   // 与两级解包输出样点同拍
);

    wire [63:0] link0_rx_tdata;
    wire [63:0] link1_rx_tdata;

    assign link0_rx_tdata = I_rx_tdata[0*64 +: 64];
    assign link1_rx_tdata = I_rx_tdata[1*64 +: 64];

    // 第一级：字节交换，得到 16bit 字（高 14 位有效）
    reg [15:0] cha_sample0_t;
    reg [15:0] cha_sample1_t;
    reg [15:0] chb_sample0_t;
    reg [15:0] chb_sample1_t;
    reg [15:0] chc_sample0_t;
    reg [15:0] chc_sample1_t;
    reg [15:0] chd_sample0_t;
    reg [15:0] chd_sample1_t;

    // 第二级：取高 14 位
    reg [13:0] cha_sample0;
    reg [13:0] cha_sample1;
    reg [13:0] chb_sample0;
    reg [13:0] chb_sample1;
    reg [13:0] chc_sample0;
    reg [13:0] chc_sample1;
    reg [13:0] chd_sample0;
    reg [13:0] chd_sample1;

    // 两个 16bit 字拼成一个 16bit 采样字：{[7:0], [15:8]} 为字节交换
    always @(posedge I_clk) begin
        cha_sample0_t <= {link0_rx_tdata[16*0 +:8], link0_rx_tdata[16*0+8 +:8]};
        cha_sample1_t <= {link0_rx_tdata[16*1 +:8], link0_rx_tdata[16*1+8 +:8]};
        chb_sample0_t <= {link0_rx_tdata[16*2 +:8], link0_rx_tdata[16*2+8 +:8]};
        chb_sample1_t <= {link0_rx_tdata[16*3 +:8], link0_rx_tdata[16*3+8 +:8]};
        chc_sample0_t <= {link1_rx_tdata[16*0 +:8], link1_rx_tdata[16*0+8 +:8]};
        chc_sample1_t <= {link1_rx_tdata[16*1 +:8], link1_rx_tdata[16*1+8 +:8]};
        chd_sample0_t <= {link1_rx_tdata[16*2 +:8], link1_rx_tdata[16*2+8 +:8]};
        chd_sample1_t <= {link1_rx_tdata[16*3 +:8], link1_rx_tdata[16*3+8 +:8]};

        cha_sample0   <= cha_sample0_t[15:2];
        cha_sample1   <= cha_sample1_t[15:2];
        chb_sample0   <= chb_sample0_t[15:2];
        chb_sample1   <= chb_sample1_t[15:2];
        chc_sample0   <= chc_sample0_t[15:2];
        chc_sample1   <= chc_sample1_t[15:2];
        chd_sample0   <= chd_sample0_t[15:2];
        chd_sample1   <= chd_sample1_t[15:2];
    end

    // data_valid：与样点同样的 2 拍延迟
    reg vld_d1;
    reg vld_d2;
    reg [15:0] frame_error_data;   // 一拍后对应接收总线
    reg [15:0] frame_error_unpack; // 与字节交换寄存器对齐
    reg [15:0] frame_error_sample; // 与14位输出寄存器对齐

    always @(posedge I_clk) begin
        vld_d1 <= I_rx_tvalid;
        vld_d2 <= vld_d1;
        // 错误按时钟推进，不能用提前一拍的valid作使能。
        frame_error_data   <= I_frame_error;
        frame_error_unpack <= frame_error_data;
        frame_error_sample <= frame_error_unpack;
    end

    assign O_data_valid = vld_d2;
    assign O_sample_error = frame_error_sample;

    assign O_cha_s0 = cha_sample0;
    assign O_cha_s1 = cha_sample1;
    assign O_chb_s0 = chb_sample0;
    assign O_chb_s1 = chb_sample1;
    assign O_chc_s0 = chc_sample0;
    assign O_chc_s1 = chc_sample1;
    assign O_chd_s0 = chd_sample0;
    assign O_chd_s1 = chd_sample1;

endmodule
