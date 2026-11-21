`timescale 1ns / 1ps
/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2026/7/1
*Module Name:ui_ad9694_config
*File Name:ui_ad9694_config.v
*Description:ad9694_config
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
//用于配置YXW9694芯片  三线spi
/************************************************************************/

module ui_ad9694_config(
    input                               I_sys_clk                  ,  //100mhz
    input                               I_rst_n                    ,

    output                              O_spi_clk                  ,	              
    output                              O_spi_cs                   ,
    output                              O_spi_mosi                 ,
     
    output                              O_config_ok                ,
    output                              O_AD9694_rst                
    );

/**********************************寄存器列表*************************************/
    localparam                          Number_regs = 'd28        ;
    wire                 [  23: 0]      write_reg[Number_regs:0]  ;
    wire                 [  23: 0]      temp_reg [Number_regs:0]  ;

	//寄存器配置列表
	assign write_reg[0]   = 24'h000081;   //寄存器复位  必须等待5ms以上才能写入其他寄存器
	assign write_reg[1]   = 24'h000102;   //数据通路复位     延迟
	assign write_reg[2]   = 24'h190800;   //模拟输入耦合方式  AC耦合
	assign write_reg[3]   = 24'h000903;   //控制接收来自spi的命令
	assign write_reg[4]   = 24'h000803;   //控制接收来自spi的命令
	assign write_reg[5]   = 24'h010800;   //时钟分频器，1分频
	assign write_reg[6]   = 24'h1C8B01;   //有，1分频还要写入的
	assign write_reg[7]   = 24'h012044;   //sysref 复位
	assign write_reg[8]   = 24'h012004;   //sysref clk上升沿捕捉  N次模式
	assign write_reg[9]   = 24'h012104;   //sysref 忽略前4个SYSREF±转换
	assign write_reg[10]  = 24'h056E00;   //jesd通道速率  8-13.1g
	assign write_reg[11]  = 24'h057049;   //jesd  L=2 M=2 F=2  全带宽模式
	assign write_reg[12]  = 24'h057210;   //sync 正常控制 引脚不反转 cmos输入 使能8/10b 
	assign write_reg[13]  = 24'h057300;   // n'输入
	assign write_reg[14]  = 24'h058B81;   // 加扰  每条链路两个通道
	assign write_reg[15]  = 24'h058C01;   // F=2
	assign write_reg[16]  = 24'h058E01;   // M=2
	assign write_reg[17]  = 24'h058F0D;   // N=14bit
	assign write_reg[18]  = 24'h058D1F;   // k=32
	assign write_reg[19]  = 24'h05902F;   // 子类1 N'=16
	assign write_reg[20]  = 24'h05C004;   // 摆动电压 634mvpp
	assign write_reg[21]  = 24'h05C104;   // 摆动电压 634mvpp
	assign write_reg[22]  = 24'h020000;   // 全带宽模式
	assign write_reg[23]  = 24'h020100;   // 全采样
	assign write_reg[24]  = 24'h000903;   //控制接收来自spi的命令
	assign write_reg[25]  = 24'h000803;   //控制接收来自spi的命令
	assign write_reg[26]  = 24'h1B8510;   //时钟精细延迟调整
	assign write_reg[27]  = 24'h000102;   //数据通路复位     延迟
	assign write_reg[28]  = 24'h000100;   //数据通路复位     延迟
	
	//延迟指示，当为F00000时，写入下一个寄存器时需延迟5mhs以上
	assign temp_reg[0]   = 24'hF00000;
	assign temp_reg[1]   = 24'hF00000;
	assign temp_reg[2]   = 24'h000000;
	assign temp_reg[3]   = 24'h000000;
	assign temp_reg[4]   = 24'h000000;
	assign temp_reg[5]   = 24'h000000;
	assign temp_reg[6]   = 24'h000000;
	assign temp_reg[7]   = 24'h000000;
	assign temp_reg[8]   = 24'h000000;
	assign temp_reg[9]   = 24'h000000;
	assign temp_reg[10]  = 24'h000000;
	assign temp_reg[11]  = 24'h000000;
	assign temp_reg[12]  = 24'h000000;
	assign temp_reg[13]  = 24'h000000;
	assign temp_reg[14]  = 24'h000000;
	assign temp_reg[15]  = 24'h000000;
	assign temp_reg[16]  = 24'h000000;
	assign temp_reg[17]  = 24'h000000;
	assign temp_reg[18]  = 24'h000000;
	assign temp_reg[19]  = 24'h000000;
	assign temp_reg[20]  = 24'h000000;
	assign temp_reg[21]  = 24'h000000;
	assign temp_reg[22]  = 24'h000000;
	assign temp_reg[23]  = 24'h000000;
	assign temp_reg[24]  = 24'h000000;
	assign temp_reg[25]  = 24'h000000;
	assign temp_reg[26]  = 24'h000000;
	assign temp_reg[27]  = 24'hF00000;
	assign temp_reg[28]  = 24'hF00000;

/**************************************************************************************/

// 状态机
// IDLE：用于初始化复位并产生O_AD9694_rst  随后自动跳转状态S1 (O_AD9694_rst 该信号未用到)
// S1 :  写入数据 寄存器数据n，写使能拉高，  当req拉低跳转S2     （req初始为高，当握手成功后拉低，传输完毕后拉高）
// S2 :  写使能拉低，等待写入完毕          当req信号拉高跳转S3
// S3 :  判断该信号是否需要延迟 需要延迟，跳转S4，不需要延迟跳转S5
// S4 :  固定延迟10ms,随后跳转S5
// S5 :  判断寄存器列表是否写完 n+1或n=0       如果未写完跳转S6,写完跳转S7
// S6 :  未写完，写下个寄存器最好间隔几个周期（工程经验）   延迟结束后跳转S1
// S7 :  寄存器列表写完了 一个较长的延时然后config_ok=1     （延迟后才拉高ok，是为了留缓冲）

	localparam  IDLE = 16'd0,
				s1   = 16'd1,
				s2   = 16'd2,
				s3   = 16'd3,
				s4   = 16'd4,
				s5   = 16'd5,
				s6   = 16'd6,
				s7   = 16'd7;
 
    reg                  [  15: 0]      state                      ;
    reg                                 wr_en                      ;
    reg                  [  31: 0]      cnt_reg                    ;
    reg                  [  31: 0]      delay_cnt                  ;
    reg                                 config_ok                  ;
    reg                  [  23: 0]      data_w                     ;
    reg                                 spi_rst_reg                ;

    wire                                spi_ready                  ;

    assign O_config_ok  = config_ok;
    assign O_AD9694_rst = spi_rst_reg;
    assign O_spi_cs     = spi_ready;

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
			s3 : begin     // S3 :  判断该信号是否需要延迟 需要延迟，跳转S4，不需要延迟跳转S5  
                if(temp_reg[cnt_reg] == 24'hF00000) begin
                    state   <= s4;
                end else begin
                    state   <= s5;
                end                   
            end
            s4 : begin    // S4 :  固定延迟10ms,随后跳转S5  
                if(delay_cnt < 'd1000000) begin
                    delay_cnt <= delay_cnt + 'b1;
                    state     <= state;
                end else begin
                    delay_cnt <= 'b0;
                    state     <= s5;                
                end
            end
            s5 : begin     //判断寄存器列表是否写完 n+1或n=0  如果未写完跳转S6,写完跳转S7     
                if(cnt_reg < Number_regs) begin
                    cnt_reg <= cnt_reg +'b1;
                    state   <= s6;
                end else begin
                    cnt_reg <= 'b0;
                    state   <= s7;
                end       
            end
            s6 : begin     //未写完，写下个寄存器最好间隔几个周期（工程经验） 延迟结束后跳转S1    
                if(delay_cnt < 'd5) begin
                    delay_cnt <= delay_cnt + 'b1;
                    state     <= state;
                end else begin
                    delay_cnt <= 'b0;
                    state     <= s1;                
                end
            end
            s7 : begin    //寄存器列表写完了 一个较长的延时然后config_ok=1跳转S6  （延迟后才拉高ok，是为了留缓冲）    
                if(delay_cnt < 'd100) begin
                    delay_cnt <= delay_cnt + 'b1;
                    state     <= state;
                end else begin
                    delay_cnt <= 'b0;
                    config_ok <= 'b1;             
                end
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
