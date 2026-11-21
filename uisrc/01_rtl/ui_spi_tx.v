`timescale 1ns / 1ps
/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2026/7/1
*Module Name:ui_spi_tx
*File Name:ui_spi_tx.v
*Description:spi_tx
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
// 该IP主要为解决芯片SPI寄存器配置。
// 数据发送的顺序是从高位到低位
// ready的时序严格等同于了SPI_SS
// 请保证输入时钟应是输出的时钟的偶次倍
/************************************************************************/


module ui_spi_tx #(
    // 注意，这里是简单的偶数分频逻辑，请保证输入时钟应是输出的时钟的偶次倍
    parameter                           sys_clk_frq   = 100_000_000  ,   //输入系统时钟的频率 100M 
    parameter                           spi_clk_frq   = 25_000_000   ,   //输出的SPI时钟频率  25M    
    parameter                           txdata_width  = 16           ,   //发送数据的位宽
    parameter                           CPOL          = 0            ,   //时钟极性 可选 0 1
    parameter                           CPHA          = 0                //时钟相位 可选 0 1
    )(
    input                               I_sys_clk                  ,
    input                               I_rst_n                    ,

    input       [txdata_width-1: 0]     I_txdata                   ,
    input                               I_s_valid                  ,
    output                              O_s_ready                  ,

    output                              O_spi_clk                  ,
    output                              O_spi_mosi                                    
    );

    localparam clk_div  = sys_clk_frq / spi_clk_frq ;  //判断分频倍数
    localparam clk_div1 = clk_div / 2 ;

/**********************************计数，并产生输出时钟*************************************/
    //该IP输入是一个并行数据，输出是串行数据，且输入输出的时钟不一致
    //所以需要一个时钟分频计数器，用于输出时钟的计数，还需要一个输出的串行数据的个数计数器。
    reg                                 ting                       ;
    reg                  [  32: 0]      cnt_width                  ;
    reg                  [   5: 0]      cnt_clk                    ;

    reg                                 clk_en1                    ;
    reg                                 clk_en2                    ;
    reg                                 clk_end                    ;
    reg                                 spi_clk                    ;

    //ting 指示是否计数，0不计数，1计数
    always @(posedge I_sys_clk or negedge I_rst_n) begin                                        
        if(!I_rst_n)                               
            ting <= 'b0  ;                            
        else if(I_s_valid && O_s_ready )    
            ting <= 'b1  ; 
        else if((cnt_width == txdata_width - 'b1) && (cnt_clk == clk_div - 'b1))                          
            ting <= 'b0  ;                                  
        else  
            ting <= ting ;                                   
    end 

    //时钟分频计数器  当(ting ==1 )，持续计数
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n)
            cnt_clk  <= 'b0 ;
        else if(ting && (cnt_clk < clk_div - 'b1))
            cnt_clk  <= cnt_clk + 'b1;
        else
            cnt_clk  <= 'b0;
    end

    //传输位宽计数
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n || (!ting))
            cnt_width  <= 'b0 ;
        else if(clk_en1)
            cnt_width  <= cnt_width + 'b1;
        else
            cnt_width  <= cnt_width;
    end

    // clk_en1 边沿1使能
    // clk_en1 边沿2使能
    // clk_end 传输结束使能
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            clk_en1 <= 'b0;
            clk_en2 <= 'b0;
            clk_end <= 'b0;
        end else if (cnt_clk == clk_div - 'b1) begin 
            clk_en1 <= 'b1;
            clk_en2 <= 'b0;
            clk_end <= 'b0;            
        end else if (cnt_clk == clk_div1- 'b1)begin
            clk_en1 <= 'b0;
            clk_en2 <= 'b1;
            clk_end <= 'b0;
        end else if (clk_en1 && (cnt_width == txdata_width - 'b1)) begin 
            clk_en1 <= 'b0;
            clk_en2 <= 'b0;
            clk_end <= 'b1;
        end else begin 
            clk_en1 <= 'b0;
            clk_en2 <= 'b0;
            clk_end <= 'b0;
        end
    end

    //先产生一个输出频率的SPI时钟
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n)
            spi_clk  <= 'b0 ;
        else if(clk_en1)
            spi_clk  <= 'b0 ;
        else if(clk_en2)
            spi_clk  <= 'b1 ;
        else
            spi_clk  <= spi_clk;
    end
    
    //spi时钟的极性控制  
    assign  O_spi_clk = (CPOL == 'b1)? ~spi_clk : spi_clk;  
    
/*****************************************************************************************/

/************************************* spi串行数据输出 ************************************/
    reg                                 spi_strobe_en              ;
    wire                                spi_strobe                 ;
    reg          [txdata_width-1: 0]    r_txdata                   ;

    // 采用的是预先填装数据，所以数据的移位次数只需移位n-1次
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n) 
            spi_strobe_en <= 'b0;
        else if ((cnt_width == 0) && (cnt_clk == clk_div - 'b1)) 
            spi_strobe_en <= 'b1;          
        else if ((cnt_width == txdata_width - 'b1) && (cnt_clk == clk_div1)) 
            spi_strobe_en <= 'b0;
        else 
            spi_strobe_en <= spi_strobe_en;
    end

    // 生成n-1次的移位时刻
    assign spi_strobe = (CPHA == 'b1)? (spi_strobe_en & clk_en2) : (spi_strobe_en & clk_en1) ;
    
    //spi移位输出
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n) 
            r_txdata <= 'b0;
        else if (I_s_valid && O_s_ready) 
            r_txdata <= I_txdata; 
        else if (spi_strobe)
            r_txdata[txdata_width-1: 0] <= {r_txdata[txdata_width-2: 0],1'b0};
        else  
            r_txdata <= r_txdata;
    end
    
    assign O_spi_mosi = r_txdata[txdata_width-1];

/*****************************************************************************************/

/************************************* 生成ready和spi_ss_n ************************************/
    reg                  [   5: 0]      cnt_end                    ;
    reg                                 busy                       ;
    //生成一个busy 信号，便于生成ready信号
    // 一个计数器 从end开始计数  计数到位宽的时钟分频的一半
    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n)
            cnt_end  <= 'b0 ;
        else if(clk_end || ((cnt_end >= 'b1) && (cnt_end < clk_div1 - 1)))
            cnt_end  <= cnt_end + 'b1;
        else
            cnt_end  <= 'b0;
    end

    always @(posedge I_sys_clk or negedge I_rst_n) begin
        if(!I_rst_n) 
            busy <= 'b0;
        else if (I_s_valid && O_s_ready) 
            busy <= 'b1;          
        else if ((cnt_end == clk_div1 - 1)) 
            busy <= 'b0;
        else 
            busy <= busy;
    end

    assign O_s_ready = ~ busy;  //这里ready的时序严格等同于了SPI_SS

/*****************************************************************************************/

endmodule
