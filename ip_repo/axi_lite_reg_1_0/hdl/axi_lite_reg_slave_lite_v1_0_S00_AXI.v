`timescale 1ns / 1ps

module axi_lite_reg_slave_lite_v1_0_S00_AXI #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 12
) (
    output reg          capture_start,
    output reg          capture_stop,

    input  wire                            S_AXI_ACLK,
    input  wire                            S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]  S_AXI_AWADDR,
    input  wire [2:0]                      S_AXI_AWPROT,
    input  wire                            S_AXI_AWVALID,
    output wire                            S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0]  S_AXI_WDATA,
    input  wire [C_S_AXI_DATA_WIDTH/8-1:0] S_AXI_WSTRB,
    input  wire                            S_AXI_WVALID,
    output wire                            S_AXI_WREADY,
    output reg [1:0]                       S_AXI_BRESP,
    output reg                             S_AXI_BVALID,
    input  wire                            S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]  S_AXI_ARADDR,
    input  wire [2:0]                      S_AXI_ARPROT,
    input  wire                            S_AXI_ARVALID,
    output wire                            S_AXI_ARREADY,
    output reg  [C_S_AXI_DATA_WIDTH-1:0]  S_AXI_RDATA,
    output reg [1:0]                       S_AXI_RRESP,
    output reg                             S_AXI_RVALID,
    input  wire                            S_AXI_RREADY
);
    // Only exact byte addresses 0x00 (START) and 0x04 (STOP) are mapped.
    // Writes with bit0 and WSTRB[0] set emit one clock pulse. Reads return zero.
    // All remaining addresses, including misaligned addresses, return SLVERR.
    localparam [C_S_AXI_ADDR_WIDTH-1:0] START_ADDR = 0;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] STOP_ADDR  = 4;

    // AW 和 W 可以任意顺序到达。收齐后提交一次，等待本笔写响应被接收。
    reg                             write_address_pending;
    reg                             write_data_pending;
    reg [C_S_AXI_ADDR_WIDTH-1:0]    write_address;
    reg [C_S_AXI_DATA_WIDTH-1:0]    write_data;
    reg [C_S_AXI_DATA_WIDTH/8-1:0]  write_strobe;

    assign S_AXI_AWREADY = S_AXI_ARESETN && !S_AXI_BVALID && !write_address_pending;
    assign S_AXI_WREADY  = S_AXI_ARESETN && !S_AXI_BVALID && !write_data_pending;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            write_address_pending <= 1'b0;
            write_data_pending    <= 1'b0;
            S_AXI_BVALID           <= 1'b0;
            S_AXI_BRESP            <= 2'b00;
            capture_start          <= 1'b0;
            capture_stop           <= 1'b0;
        end else begin
            capture_start <= 1'b0;
            capture_stop  <= 1'b0;

            if (S_AXI_AWREADY && S_AXI_AWVALID) begin
                write_address <= S_AXI_AWADDR;
                write_address_pending <= 1'b1;
            end
            if (S_AXI_WREADY && S_AXI_WVALID) begin
                write_data   <= S_AXI_WDATA;
                write_strobe <= S_AXI_WSTRB;
                write_data_pending <= 1'b1;
            end

            if (write_address_pending && write_data_pending) begin
                S_AXI_BRESP <= 2'b00;
                case (write_address)
                    START_ADDR: capture_start <= write_strobe[0] && write_data[0];
                    STOP_ADDR:  capture_stop  <= write_strobe[0] && write_data[0];
                    default:    S_AXI_BRESP <= 2'b10;
                endcase
                write_address_pending <= 1'b0;
                write_data_pending    <= 1'b0;
                S_AXI_BVALID           <= 1'b1;
            end else if (S_AXI_BVALID && S_AXI_BREADY) begin
                S_AXI_BVALID <= 1'b0;
            end
        end
    end

    // 在 AR 握手时锁存读值，RREADY 到来之前保持数据和响应有效。
    assign S_AXI_ARREADY = S_AXI_ARESETN && !S_AXI_RVALID;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_RDATA  <= 0;
            S_AXI_RVALID <= 1'b0;
            S_AXI_RRESP  <= 2'b00;
        end else if (S_AXI_ARREADY && S_AXI_ARVALID) begin
            S_AXI_RDATA <= 0;
            case (S_AXI_ARADDR)
                START_ADDR, STOP_ADDR: S_AXI_RRESP <= 2'b00;
                default:               S_AXI_RRESP <= 2'b10;
            endcase
            S_AXI_RVALID <= 1'b1;
        end else if (S_AXI_RVALID && S_AXI_RREADY) begin
            S_AXI_RVALID <= 1'b0;
        end
    end
endmodule
