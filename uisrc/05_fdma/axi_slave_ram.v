`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : axi_slave_ram.v
* Description:
*   仅用于仿真的 AXI4 从设备模型: 256bit 数据、支持 outstanding、
*   支持 INCR burst, 数据存在一个寄存器数组里。
*   - 只为验证 ui_FDMA / fdma_block_rw 的时序与数据正确性, 不可综合;
*   - 不做 4KB 越界检查(AXI 协议由 FDMA 保证), 也不做窄传输/非对齐;
*   - 地址按字对齐取模到 MEM_WORDS 范围内, 超过会回卷(仿真时注意地址范围)。
*************************************************************************/
module axi_slave_ram #(
    parameter integer AW        = 32,
    parameter integer DW        = 256,
    parameter integer MEM_WORDS = 32768,      // 32768 x 32B = 1MB
    parameter integer QD        = 8           // AW/AR 队列深度
)(
    input  wire             clk,
    input  wire             rstn,

    input  wire [AW-1:0]    s_awaddr,
    input  wire [7:0]       s_awlen,
    input  wire             s_awvalid,
    output wire             s_awready,

    input  wire [DW-1:0]    s_wdata,
    input  wire             s_wlast,
    input  wire             s_wvalid,
    output wire             s_wready,

    output wire [1:0]       s_bresp,
    output reg              s_bvalid,
    input  wire             s_bready,

    input  wire [AW-1:0]    s_araddr,
    input  wire [7:0]       s_arlen,
    input  wire             s_arvalid,
    output wire             s_arready,

    output wire [DW-1:0]    s_rdata,
    output wire             s_rlast,
    output wire             s_rvalid,
    input  wire             s_rready,

    output reg  [31:0]      wr_beat_cnt,      // 统计: 写进多少拍
    output reg  [31:0]      rd_beat_cnt       // 统计: 读出多少拍
);

    reg [DW-1:0] mem [0:MEM_WORDS-1];

    assign s_bresp = 2'b00;

    //==================================================================
    // AW 队列
    //==================================================================
    reg [AW-1:0] aw_addr_q [0:QD-1];
    reg [7:0]    aw_len_q  [0:QD-1];
    reg [31:0]   aw_wp, aw_rp;
    wire [31:0]  aw_cnt = aw_wp - aw_rp;

    assign s_awready = (aw_cnt < QD);

    always @(posedge clk) begin
        if (s_awvalid && s_awready) begin
            aw_addr_q[aw_wp[2:0]] <= s_awaddr;
            aw_len_q [aw_wp[2:0]] <= s_awlen;
        end
    end

    always @(posedge clk) begin
        if (!rstn) aw_wp <= 0;
        else if (s_awvalid && s_awready) aw_wp <= aw_wp + 1;
    end

    //==================================================================
    // W 通道: 按 AW 队列顺序落 memory
    //==================================================================
    reg [AW-1:0] w_addr;
    reg [7:0]    w_beat;
    reg          w_active;

    assign s_wready = (aw_cnt != 0) && w_active && !s_bvalid;

    always @(posedge clk) begin
        if (!rstn) begin
            aw_rp      <= 0;
            w_addr     <= {AW{1'b0}};
            w_beat     <= 8'd0;
            w_active   <= 1'b0;
            s_bvalid   <= 1'b0;
            wr_beat_cnt<= 32'd0;
        end
        else begin
            if (s_bvalid && s_bready)
                s_bvalid <= 1'b0;

            if (!w_active) begin
                if (aw_cnt != 0) begin
                    w_addr   <= aw_addr_q[aw_rp[2:0]];
                    w_beat   <= 8'd0;
                    w_active <= 1'b1;
                end
            end
            else if (s_wvalid && s_wready) begin
                mem[(w_addr >> 5) % MEM_WORDS] <= s_wdata;
                w_addr      <= w_addr + 32;
                wr_beat_cnt <= wr_beat_cnt + 1;
                if (w_beat == aw_len_q[aw_rp[2:0]]) begin
                    aw_rp    <= aw_rp + 1;
                    w_beat   <= 8'd0;
                    w_active <= 1'b0;
                    s_bvalid <= 1'b1;
                end
                else begin
                    w_beat <= w_beat + 8'd1;
                end
            end
        end
    end

    //==================================================================
    // AR 队列
    //==================================================================
    reg [AW-1:0] ar_addr_q [0:QD-1];
    reg [7:0]    ar_len_q  [0:QD-1];
    reg [31:0]   ar_wp, ar_rp;
    wire [31:0]  ar_cnt = ar_wp - ar_rp;

    assign s_arready = (ar_cnt < QD);

    always @(posedge clk) begin
        if (s_arvalid && s_arready) begin
            ar_addr_q[ar_wp[2:0]] <= s_araddr;
            ar_len_q [ar_wp[2:0]] <= s_arlen;
        end
    end

    always @(posedge clk) begin
        if (!rstn) ar_wp <= 0;
        else if (s_arvalid && s_arready) ar_wp <= ar_wp + 1;
    end

    //==================================================================
    // R 通道
    //==================================================================
    reg [AW-1:0] r_addr;
    reg [7:0]    r_beat, r_len;
    reg          r_active;

    assign s_rdata  = mem[(r_addr >> 5) % MEM_WORDS];
    assign s_rvalid = r_active;
    assign s_rlast  = r_active && (r_beat == r_len);

    always @(posedge clk) begin
        if (!rstn) begin
            ar_rp      <= 0;
            r_addr     <= {AW{1'b0}};
            r_beat     <= 8'd0;
            r_len      <= 8'd0;
            r_active   <= 1'b0;
            rd_beat_cnt<= 32'd0;
        end
        else begin
            if (!r_active) begin
                if (ar_cnt != 0) begin
                    r_addr   <= ar_addr_q[ar_rp[2:0]];
                    r_len    <= ar_len_q [ar_rp[2:0]];
                    r_beat   <= 8'd0;
                    r_active <= 1'b1;
                end
            end
            else if (s_rvalid && s_rready) begin
                r_addr      <= r_addr + 32;
                rd_beat_cnt <= rd_beat_cnt + 1;
                if (r_beat == r_len) begin
                    ar_rp    <= ar_rp + 1;
                    r_beat   <= 8'd0;
                    r_active <= 1'b0;
                end
                else begin
                    r_beat <= r_beat + 8'd1;
                end
            end
        end
    end

endmodule
