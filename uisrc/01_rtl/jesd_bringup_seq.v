/*******************************MILIANKE*******************************
* Company : MiLianKe Electronic Technology Co., Ltd.
* WebSite:https://www.milianke.com
* TechWeb:https://www.uisrc.com
* Module Name: jesd_bringup_seq
* File Name  : jesd_bringup_seq.v
* Description: JESD204B 上电配置 / 复位 / 子类1 同步时序
*              本模块由 top.v 原 201~296 行原样搬出，逐拍行为与原代码一致。
*
* 时序（I_sys_clk = 100 MHz，1 拍 = 10 ns）：
*   IDLE : 等待 AD9694 SPI 配置完成（I_cfg_ok = 1）
*   s1   : 固定延时 1000 拍（约 10.0 us）
*   s2   : O_jesd_rx_reset = 1，保持 1000 拍
*   s3   : O_jesd_rx_reset = 0，保持 200000 拍（约 2.0 ms）
*   s4   : O_jesd_config_start = 1，保持 2 拍
*   s5   : O_jesd_config_start = 0，保持 100000 拍（约 1.0 ms）
*   s6   : O_lmk_pulse = 1，保持 2 拍（触发 LMK04828 发一次 sysref）
*   s7   : O_lmk_pulse = 0，停在此状态
*
* 注意：
*   1) 复位为“同步复位”，敏感表只有 posedge I_sys_clk，与原代码一致；
*      不要改成异步复位，否则 I_cfg_ok 下降沿处的行为会改变。
*   2) 状态机走到 s7 后不再动作，需要重新上电或拉低 I_cfg_ok 才能重来。
*********************************************************************/
`timescale 1ns / 1ps

module jesd_bringup_seq
(
    input  wire            I_sys_clk           ,  // 100 MHz 系统时钟
    input  wire            I_cfg_ok            ,  // AD9694_SPI_config_OK，低电平复位

    output reg             O_jesd_rx_reset     ,  // JESD204B core 复位
    output reg             O_jesd_config_start ,  // JESD204B 配置启动
    output reg             O_lmk_pulse         ,  // 对应原 LMK04828_puls_mode
    output wire [   7: 0]  O_state                // 当前状态（调试 / ILA 用）
);

    // 状态编码：与原代码同名，便于逐行对照
    localparam [7:0] IDLE = 8'd0;
    localparam [7:0] s1   = 8'd1;
    localparam [7:0] s2   = 8'd2;
    localparam [7:0] s3   = 8'd3;
    localparam [7:0] s4   = 8'd4;
    localparam [7:0] s5   = 8'd5;
    localparam [7:0] s6   = 8'd6;
    localparam [7:0] s7   = 8'd7;

    // 各状态保持拍数：与原代码中的常数逐字一致
    localparam [31:0] DLY_S1 = 32'd1000   ;
    localparam [31:0] DLY_S2 = 32'd1000   ;
    localparam [31:0] DLY_S3 = 32'd200000 ;
    localparam [31:0] DLY_S4 = 32'd1      ;
    localparam [31:0] DLY_S5 = 32'd100000 ;
    localparam [31:0] DLY_S6 = 32'd1      ;

    reg [7:0]  state = IDLE;
    reg [31:0] delay_cnt;

    assign O_state = state;

    always @ (posedge I_sys_clk) begin
        if (!I_cfg_ok) begin
            delay_cnt           <= 32'd0;
            O_jesd_rx_reset     <= 1'b0;
            O_jesd_config_start <= 1'b0;
            O_lmk_pulse         <= 1'b0;
            state               <= IDLE;
        end else begin
            case (state)
                IDLE: begin
                    if (I_cfg_ok == 1'b1) begin
                        state <= s1;
                    end else begin
                        state <= IDLE;
                    end
                end
                // s1 固定延时
                s1: begin
                    if (delay_cnt < DLY_S1) begin
                        delay_cnt <= delay_cnt + 32'd1;
                    end else begin
                        delay_cnt <= 32'd0;
                        state     <= s2;
                    end
                end
                // s2 / s3 产生 jesd204b 的复位信号
                s2: begin
                    O_jesd_rx_reset <= 1'b1;
                    if (delay_cnt < DLY_S2) begin
                        delay_cnt <= delay_cnt + 32'd1;
                    end else begin
                        delay_cnt <= 32'd0;
                        state     <= s3;
                    end
                end
                s3: begin
                    O_jesd_rx_reset <= 1'b0;
                    if (delay_cnt < DLY_S3) begin
                        delay_cnt <= delay_cnt + 32'd1;
                    end else begin
                        delay_cnt <= 32'd0;
                        state     <= s4;
                    end
                end
                // s4 / s5 产生 jesd204b 的配置启动信号
                s4: begin
                    O_jesd_config_start <= 1'b1;
                    if (delay_cnt < DLY_S4) begin
                        delay_cnt <= delay_cnt + 32'd1;
                    end else begin
                        delay_cnt <= 32'd0;
                        state     <= s5;
                    end
                end
                s5: begin
                    O_jesd_config_start <= 1'b0;
                    if (delay_cnt < DLY_S5) begin
                        delay_cnt <= delay_cnt + 32'd1;
                    end else begin
                        delay_cnt <= 32'd0;
                        state     <= s6;
                    end
                end
                // s6 / s7 产生一次 lmk 脉冲，用于触发 sysref 完成子类1 同步
                s6: begin
                    O_lmk_pulse <= 1'b1;
                    if (delay_cnt < DLY_S6) begin
                        delay_cnt <= delay_cnt + 32'd1;
                    end else begin
                        delay_cnt <= 32'd0;
                        state     <= s7;
                    end
                end
                s7: begin
                    O_lmk_pulse <= 1'b0;
                    state       <= state;
                end
                default: state <= IDLE;
            endcase
        end
    end

endmodule
