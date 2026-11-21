`timescale 1ns / 1ps
/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2026/7/2
*Module Name:ui_lmk04828_config
*File Name:ui_lmk04828_config.v
*Description:lmk04828_config
*The reference demo provided by Milianke is only used for learning.
*We cannot ensure that the demo itself is free of bugs, so users
*should be responsible for the technical problems and consequences
*caused by the use of their own products.
*Copyright: Copyright (c) MiLianKe
*All rights reserved.
*Revision: 1.0
*Signal description
*1) I_ input
*2) O_ output
*3) IO_ input output
*4) S_system internal signal
*5) n_ activ low
*6) dg_ debug signal
*7) r_ delay or register
*8) s_ state mechine
*********************************************************************/

/************************************************************************/
//用于配置LMK04828芯片  三线spi
//sysref信号通过脉冲控制发出
//LMK04828的reset引脚，寄存器设置的是高电平复位
/************************************************************************/


module ui_lmk04828_config(
    input                               I_sys_clk                  , //100mhz即可
    input                               I_rst_n                    ,

    output                              O_spi_clk                  ,
    output                              O_spi_mosi                 ,
    output                              O_spi_cs                   ,

    input                               I_pulse                    , //用于控制产生sysref的脉冲信号
    output                              O_lmk04828_rst             , //高电平复位
    output                              O_config_ok                  
    );

/**********************************寄存器列表*************************************/
    localparam                          Number_regs = 'd127       ;   //寄存器列表长度
    wire                 [  23: 0]      write_reg[Number_regs:0]  ;   //寄存器位宽24位
    
    //寄存器列表
    assign write_reg[0]   = 24'h000090;
    assign write_reg[1]   = 24'h000010;
    assign write_reg[2]   = 24'h000200;
    assign write_reg[3]   = 24'h000306;
    assign write_reg[4]   = 24'h0004D0;
    assign write_reg[5]   = 24'h00055B;
    assign write_reg[6]   = 24'h000600;
    assign write_reg[7]   = 24'h000C51;
    assign write_reg[8]   = 24'h000D04;
    assign write_reg[9]   = 24'h01000A;
    assign write_reg[10]  = 24'h010155;
    assign write_reg[11]  = 24'h010255;
    assign write_reg[12]  = 24'h010300;
    assign write_reg[13]  = 24'h010422;
    assign write_reg[14]  = 24'h010500;
    assign write_reg[15]  = 24'h0106F0;
    assign write_reg[16]  = 24'h010711;
    assign write_reg[17]  = 24'h010810;
    assign write_reg[18]  = 24'h010955;
    assign write_reg[19]  = 24'h010A55;
    assign write_reg[20]  = 24'h010B00;
    assign write_reg[21]  = 24'h010C22;
    assign write_reg[22]  = 24'h010D00;
    assign write_reg[23]  = 24'h010EF0;
    assign write_reg[24]  = 24'h010F00;
    assign write_reg[25]  = 24'h01100A;
    assign write_reg[26]  = 24'h011155;
    assign write_reg[27]  = 24'h011255;
    assign write_reg[28]  = 24'h011300;
    assign write_reg[29]  = 24'h011402;
    assign write_reg[30]  = 24'h011500;
    assign write_reg[31]  = 24'h0116F0;
    assign write_reg[32]  = 24'h011701;
    assign write_reg[33]  = 24'h01180A;
    assign write_reg[34]  = 24'h011955;
    assign write_reg[35]  = 24'h011A55;
    assign write_reg[36]  = 24'h011B00;
    assign write_reg[37]  = 24'h011C02;
    assign write_reg[38]  = 24'h011D00;
    assign write_reg[39]  = 24'h011EF0;
    assign write_reg[40]  = 24'h011F01;
    assign write_reg[41]  = 24'h012019;
    assign write_reg[42]  = 24'h012155;
    assign write_reg[43]  = 24'h012255;
    assign write_reg[44]  = 24'h012300;
    assign write_reg[45]  = 24'h012422;
    assign write_reg[46]  = 24'h012500;
    assign write_reg[47]  = 24'h0126F0;
    assign write_reg[48]  = 24'h012700;
    assign write_reg[49]  = 24'h012805;
    assign write_reg[50]  = 24'h012955;
    assign write_reg[51]  = 24'h012A55;
    assign write_reg[52]  = 24'h012B00;
    assign write_reg[53]  = 24'h012C22;
    assign write_reg[54]  = 24'h012D00;
    assign write_reg[55]  = 24'h012EF0;
    assign write_reg[56]  = 24'h012F55;
    assign write_reg[57]  = 24'h013019;
    assign write_reg[58]  = 24'h013155;
    assign write_reg[59]  = 24'h013255;
    assign write_reg[60]  = 24'h013300;
    assign write_reg[61]  = 24'h013402;
    assign write_reg[62]  = 24'h013500;
    assign write_reg[63]  = 24'h0136F0;
    assign write_reg[64]  = 24'h013700;
    assign write_reg[65]  = 24'h013800;
    assign write_reg[66]  = 24'h013902;
    assign write_reg[67]  = 24'h013A01;
    assign write_reg[68]  = 24'h013B40;
    assign write_reg[69]  = 24'h013C00;
    assign write_reg[70]  = 24'h013D08;
    assign write_reg[71]  = 24'h013E03;
    assign write_reg[72]  = 24'h013F00;
    assign write_reg[73]  = 24'h01400A;
    assign write_reg[74]  = 24'h014100;
    assign write_reg[75]  = 24'h014200;
    assign write_reg[76]  = 24'h014313;
    assign write_reg[77]  = 24'h0144FF;
    assign write_reg[78]  = 24'h01457F;
    assign write_reg[79]  = 24'h014608;
    assign write_reg[80]  = 24'h01470A;
    assign write_reg[81]  = 24'h014802;
    assign write_reg[82]  = 24'h014942;
    assign write_reg[83]  = 24'h014A02;
    assign write_reg[84]  = 24'h014B32;
    assign write_reg[85]  = 24'h014C00;
    assign write_reg[86]  = 24'h014D15;     
    assign write_reg[87]  = 24'h014ED5;
    assign write_reg[88]  = 24'h014F7F;
    assign write_reg[89]  = 24'h01501F;
    assign write_reg[90]  = 24'h015102;
    assign write_reg[91]  = 24'h015200;
    assign write_reg[92]  = 24'h015300;
    assign write_reg[93]  = 24'h015428;
    assign write_reg[94]  = 24'h015500;
    assign write_reg[95]  = 24'h015628;
    assign write_reg[96]  = 24'h015700;
    assign write_reg[97]  = 24'h015828;
    assign write_reg[98]  = 24'h015900;
    assign write_reg[99]  = 24'h015A64;	
    assign write_reg[100] = 24'h015BD4;
    assign write_reg[101] = 24'h015C20;
    assign write_reg[102] = 24'h015D00;
    assign write_reg[103] = 24'h015E00;
    assign write_reg[104] = 24'h015F0B;     
    assign write_reg[105] = 24'h016000;
    assign write_reg[106] = 24'h016101;
    assign write_reg[107] = 24'h0162A4;
    assign write_reg[108] = 24'h016300;
    assign write_reg[109] = 24'h016400;
    assign write_reg[110] = 24'h01650C;
    assign write_reg[111] = 24'h0171AA;
    assign write_reg[112] = 24'h017202;
    assign write_reg[113] = 24'h017C15;
    assign write_reg[114] = 24'h017D33;
    assign write_reg[115] = 24'h016600;
    assign write_reg[116] = 24'h016700;
    assign write_reg[117] = 24'h016805;
    assign write_reg[118] = 24'h016959;
    assign write_reg[119] = 24'h016A60;     
    assign write_reg[120] = 24'h016B00;
    assign write_reg[121] = 24'h016C00;
    assign write_reg[122] = 24'h016D00;
    assign write_reg[123] = 24'h016E13;
    assign write_reg[124] = 24'h017300;
    assign write_reg[125] = 24'h018200;
    assign write_reg[126] = 24'h018300;
    assign write_reg[127] = 24'h018400;

    localparam puls_reg=24'h013E03;              //用于触发lmk04828发出sysref
/**************************************************************************************/
// 状态机
// IDLE：用于初始化复位并产生lmk04828_rst  随后自动跳转状态S1
// S1 :  写入数据 寄存器数据n，写使能拉高，  当req拉低跳转S2     （req初始为高，当握手成功后拉低，传输完毕后拉高）
// S2 :  写使能拉低，等待写入完毕          当req信号拉高跳转S3
// S3 :  判断寄存器列表是否写完 n+1或n=0       如果未写完跳转S4,写完跳转S5
// S4 :  未写完，写下个寄存器最好间隔几个周期（工程经验）   延迟结束后跳转S1
// S5 :  寄存器列表写完了 一个较长的延时然后config_ok=1跳转S6            （延迟后才拉高ok，是为了留缓冲）
// S6 :  pulse_mode判读  如果pulse_mode拉高跳转s7，否则一直等待
// S7 :  写入控制sysref的寄存器，拉高wr_en  当req拉低跳转S8
// S8 :  写使能拉低，等待写入完毕           当req信号拉高跳转S6   最终死循环等待pulse_mode
    localparam  IDLE = 16'd0,
                s1   = 16'd1,
                s2   = 16'd2,
                s3   = 16'd3,
                s4   = 16'd4,
                s5   = 16'd5,
                s6   = 16'd6,
                s7   = 16'd7,
                s8   = 16'd8;

    reg                  [  15: 0]      state                      ;
    reg                                 wr_en                      ;
    reg                  [  31: 0]      cnt_reg                    ;
    reg                  [  31: 0]      delay_cnt                  ;
    reg                                 config_ok                  ;
    reg                  [  23: 0]      data_w                     ;
    reg                                 spi_rst_reg                ;

    wire                                spi_ready                  ;

    assign O_config_ok    = config_ok;
    assign O_lmk04828_rst = spi_rst_reg;
    assign O_spi_cs       = spi_ready;

    always @(posedge I_sys_clk or negedge I_rst_n) begin                                        
        if(!I_rst_n) begin
            state        <=  IDLE;
            wr_en        <= 'b0 ; 
            cnt_reg      <= 'b0 ;
            delay_cnt    <= 'b0 ;
            config_ok    <= 'b0 ;
            data_w       <= 'b0 ;
            spi_rst_reg  <= 'b0 ;                                                                                                   
        end else begin 
            case(state)
            IDLE: begin    //IDLE：用于产生lmk04828_rst  随后自动跳转状态S1
                if (delay_cnt < 'd10) begin
                    delay_cnt   <= delay_cnt+1;
                    spi_rst_reg <= 'b0;
                end else if ((delay_cnt >= 'd10) && (delay_cnt < 'd20)) begin   //复位
                    delay_cnt   <= delay_cnt+1;
                    spi_rst_reg <= 'b1;                
                end else if ((delay_cnt >= 'd20) && (delay_cnt < 'd40)) begin   //延迟
                    delay_cnt   <= delay_cnt+1;
                    spi_rst_reg <= 'b0;  
                end else begin
                    delay_cnt   <= 'b0;
                    spi_rst_reg <= 'b0;  
                    state       <=  s1;
                end                	
            end
            s1 : begin     //写入数据写使能拉高，  当req拉低跳转S2     
                data_w <= write_reg[cnt_reg];
                wr_en  <= 'b1;
                if(spi_ready == 'b0)
                    state <= s2;
                else
                    state <= state;
            end
            s2 : begin     //写使能拉低，等待写入完毕          当req信号拉高跳转S3     
                wr_en  <= 'b0;
                if(spi_ready == 'b1)
                    state <= s3;
                else
                    state <= state;
            end
            s3 : begin     //判断寄存器列表是否写完 n+1或n=0  如果未写完跳转S4,写完跳转S5     
                if(cnt_reg < Number_regs) begin
                    cnt_reg <= cnt_reg +'b1;
                    state   <= s4;
                end else begin
                    cnt_reg <= 'b0;
                    state   <= s5;
                end
                    
            end
            s4 : begin     //未写完，写下个寄存器最好间隔几个周期（工程经验） 延迟结束后跳转S1    
                if(delay_cnt < 'd5) begin
                    delay_cnt <= delay_cnt + 'b1;
                    state     <= state;
                end else begin
                    delay_cnt <= 'b0;
                    state     <= s1;                
                end
            end
            s5 : begin    //寄存器列表写完了 一个较长的延时然后config_ok=1跳转S6  （延迟后才拉高ok，是为了留缓冲）    
                if(delay_cnt < 'd100) begin
                    delay_cnt <= delay_cnt + 'b1;
                    state     <= state;
                end else begin
                    delay_cnt <= 'b0;
                    config_ok <= 'b1;
                    state     <= s6;                
                end
            end
            s6 : begin     //I_pulse判读  如果I_pulse拉高跳转s7，否则一直等待     
                if(I_pulse == 'b1 ) begin
                    state   <= s7;
                end else begin
                    state   <= state;
                end                    
            end
            s7 : begin     //写入控制sysref的寄存器，拉高wr_en  当req拉低跳转S8 
                data_w <= puls_reg;
                wr_en  <= 'b1;
                if(spi_ready == 'b0)
                    state <= s8;
                else
                    state <= state;
            end
            s8 : begin     //写使能拉低，等待写入完毕   当req信号拉高跳转S6   最终死循环等待pulse_mode  
                wr_en  <= 'b0;
                if(spi_ready == 'b1)
                    state <= s6;
                else
                    state <= state;
            end
            endcase
       end                                    
    end                                          

/**************************************************************************************/
    //SPI系统时钟100mhz,分频后输出的时钟为10mhz
    ui_spi_tx # (
        .sys_clk_frq                        (100_000_000               ),
        .spi_clk_frq                        (10_000_000                ),
        .txdata_width                       (24                        ),
        .CPOL                               (0                         ),
        .CPHA                               (0                         ) 
    )
    ui_spi_tx_inst (
        .I_sys_clk                          (I_sys_clk                 ),
        .I_rst_n                            (I_rst_n                   ),
        .I_txdata                           (data_w                    ),
        .I_s_valid                          (wr_en                     ),
        .O_s_ready                          (spi_ready                 ),
        .O_spi_clk                          (O_spi_clk                 ),
        .O_spi_mosi                         (O_spi_mosi                ) 
    );


endmodule
