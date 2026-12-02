`timescale 1ns / 1ps
// ADC 采集复位输出寄存 / Registered ADC capture reset.
// 基础复位保持异步拉低；同域 INIT 清理在时钟沿生效，避免组合门直接进入 FIFO 跨域复位链。
module capture_adc_reset (
    // ADC 时钟与已经完成释放同步的基础复位。
    input                               clk_adc          , // 250 MHz ADC 采集时钟
    input                               base_rstn_adc    , // 低有效基础复位，允许异步断言
    input                               clear_adc        , // 已同步到 ADC 域的会话清理保持电平
    output                              capture_rstn_adc   // 低有效采集复位，直接来自寄存器
);

    //--------------寄存器信号--------------//
    // FPGA 配置完成时保持采集复位；基础复位释放和 INIT 清理都在 ADC 时钟沿更新。
    reg                                 capture_release_adc = 1'b0;

    //-------------输出信号连线-------------//
    // 不在寄存器输出之后再合并其他复位条件，使 FIFO 复位跨域的源端保持单一触发器。
    assign capture_rstn_adc = capture_release_adc;

    //-------------采集复位控制-------------//
    // 基础复位在时钟停摆时仍可拉低输出；clear_adc 由同域同步器产生，进入本级后再生效。
    always @(posedge clk_adc or negedge base_rstn_adc) begin
        if (!base_rstn_adc) begin
            capture_release_adc <= 1'b0;
        end else begin
            capture_release_adc <= !clear_adc;
        end
    end

endmodule
