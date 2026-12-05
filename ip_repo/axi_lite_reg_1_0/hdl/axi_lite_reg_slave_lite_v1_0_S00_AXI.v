`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL work
// Create Date:     2026/11/21
// Design Name:     axi_lite_reg_slave_lite_v1_0_S00_AXI
// Module Name:     axi_lite_reg_slave_lite_v1_0_S00_AXI
// Description:     External-sync window capture control; see module specification.
// Simulations:     verification/WINDOW_CAPTURE_VALIDATION.md
// Referrences:     spec/axi_lite_reg_slave_lite_v1_0_S00_AXI_spec.md
// Dependencies:    Existing project clock, reset and interface contracts
// Version:         V1.0
// Revision Date:   2026/11/21
// History:
// Time             Version     Revised by        Contents
// 2026/11/21       V1.0        AI-assisted       Configurable synchronized windows.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助实现
// 创建日期:        2026年11月21日
// 设计名称:        axi_lite_reg_slave_lite_v1_0_S00_AXI
// 模块名称:        axi_lite_reg_slave_lite_v1_0_S00_AXI
// 模块说明:        窗口采集AXI-Lite命令、参数与状态寄存器。
// 仿真工程:        verification/WINDOW_CAPTURE_VALIDATION.md
// 参考资料:        spec/axi_lite_reg_slave_lite_v1_0_S00_AXI_spec.md
// 依赖文件:        保持本工程既有时钟、复位和接口合同
// 当前版本:        V1.0
// 修订日期:        2026年11月21日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月21日   V1.0        AI 辅助           实现外部同步及可配置窗口

// DAS窗口寄存器：AW/W独立缓存，参数在停止排空后更新，读快照在反压时保持。
// 规格见 spec/axi_lite_reg_slave_lite_v1_0_S00_AXI_spec.md。
module axi_lite_reg_slave_lite_v1_0_S00_AXI #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 12
) (
    output                                       capture_start               , // 有效 START 写事务产生的单拍命令
    output                                       capture_stop                , // 有效 STOP 写事务产生的单拍命令
    input                                        S_AXI_ACLK                  , // AXI-Lite 所属时钟
    input                                        S_AXI_ARESETN               , // AXI-Lite 低有效同步复位
    input        [C_S_AXI_ADDR_WIDTH-1:0]        S_AXI_AWADDR                , // 写寄存器字节偏移，完整译码避免地址别名
    input        [2:0]                           S_AXI_AWPROT                , // AXI 保护属性，当前寄存器不区分权限
    input                                        S_AXI_AWVALID               , // 写地址有效；与 READY 同周期完成握手
    output                                       S_AXI_AWREADY               , // 写地址可接收；反压期间发送方保持载荷
    input        [C_S_AXI_DATA_WIDTH-1:0]        S_AXI_WDATA                 , // 写入寄存器或命令的32位数据
    input        [C_S_AXI_DATA_WIDTH/8-1:0]      S_AXI_WSTRB                 , // 写数据字节使能，零掩码不改变可写寄存器
    input                                        S_AXI_WVALID                , // 写数据有效；与 READY 同周期完成握手
    output                                       S_AXI_WREADY                , // 写数据可接收；反压期间发送方保持载荷
    output       [1:0]                           S_AXI_BRESP                 , // 写响应：合法操作 OKAY，否则 SLVERR
    output                                       S_AXI_BVALID                , // 写响应有效；与 READY 同周期完成握手
    input                                        S_AXI_BREADY                , // 写响应可接收；反压期间发送方保持载荷
    input        [C_S_AXI_ADDR_WIDTH-1:0]        S_AXI_ARADDR                , // 读寄存器字节偏移，完整译码避免地址别名
    input        [2:0]                           S_AXI_ARPROT                , // AXI 保护属性，当前寄存器不区分权限
    input                                        S_AXI_ARVALID               , // 读地址有效；与 READY 同周期完成握手
    output                                       S_AXI_ARREADY               , // 读地址可接收；反压期间发送方保持载荷
    output       [C_S_AXI_DATA_WIDTH-1:0]        S_AXI_RDATA                 , // 寄存器读取快照，反压期间保持
    output       [1:0]                           S_AXI_RRESP                 , // 读响应：合法映射 OKAY，否则 SLVERR
    output                                       S_AXI_RVALID                , // 读数据有效；与 READY 同周期完成握手
    input                                        S_AXI_RREADY                , // 读数据可接收；反压期间发送方保持载荷

    // 以下信号均属于S_AXI_ACLK域；busy覆盖配置、等待触发、采集及排空。
    output       [31:0]                          window_samples              , // 当前窗口样点数，复位5000点
    output       [31:0]                          trigger_delay               , // 当前触发延迟，单位4ns，复位0
    input                                        capture_busy                , // 配置、武装、采样或排空未结束
    input                                        capture_ready               , // DDR 邮箱已就绪
    input                                        capture_empty               , // 已发布帧全部消费且采集链空闲
    input        [31:0]                          capture_status              , // 主机时钟域状态快照，供0x10读取
    output                                       capture_raw_adc , // 模式输出
    output wire                                  session_request             , // 命令提交脉冲
    output wire [231:0]                          session_payload             , // 序号32 操作8 会话128 ACK64
    input  wire                                  session_busy                , // 跨域请求正在执行
    input  wire [895:0]                          session_response            , // 二十八个只读返回字
    output wire [31:0]                          capture_data_mode             // 完整模式寄存器
);
    // 会话命令暂存区：0x40..0x4C为会话ID，0x50..0x54为ACK64。
    reg [191:0] session_arguments;
    reg [31:0]  session_sequence;
    reg [231:0] session_payload_o;
    reg         session_request_o;
    assign session_payload = session_payload_o;
    assign session_request = session_request_o;
    //-------------配置参数区域-------------//
    localparam [C_S_AXI_ADDR_WIDTH-1:0] START_ADDR  = 'h00;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] STOP_ADDR   = 'h04;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] WINDOW_ADDR = 'h08;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] DELAY_ADDR  = 'h0c;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] STATUS_ADDR = 'h10;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] MODE_ADDR   = 'h14;

    //--------------写通道缓存--------------//
    reg                               write_address_pending; // AW 已握手、等待配对 W 或提交
    reg                               write_data_pending; // W 已握手、等待配对 AW 或提交
    reg [C_S_AXI_ADDR_WIDTH-1:0]       write_address; // 独立缓存的完整写偏移，包含对齐检查位
    reg [31:0]                        write_data; // 独立缓存的32位写数据
    reg [3:0]                         write_strobe; // 与写数据同时缓存的字节使能
    wire [31:0]                       write_mask; // WSTRB 展开为32位合并掩码
    wire [31:0]                       merged_samples; // 按字节使能合并后的待验证点数
    wire [31:0]                       merged_delay; // 按字节使能合并后的延迟
    wire [31:0]                       merged_mode; // 保留位也参与校验，拒绝0/1之外的模式
    wire                              samples_valid; // 点数范围和8点对齐同时满足

    //---------------输出寄存器--------------//
    reg        capture_start_o; // START 脉冲输出寄存器
    reg        capture_stop_o; // STOP 脉冲输出寄存器
    reg [31:0] window_samples_o; // 通过合法性校验后才更新的窗口点数
    reg [31:0] trigger_delay_o; // 仅非忙时可更新的延迟
    reg        capture_raw_adc_o; // 默认幅相；修改模式要求旧帧全部消费
    reg [31:0] capture_data_mode_o; // 不截断非法值后再判断
    reg [1:0]  write_response_o; // 锁定的 OKAY 或 SLVERR 写响应
    reg        write_valid_o; // 写响应保持至 BREADY 接收
    reg [31:0] read_data_o; // AR 握手时锁定的读取快照
    reg [1:0]  read_response_o; // 与读取快照同时锁定的响应
    reg        read_valid_o; // 读响应保持至 RREADY 接收

    //-------------其他信号连线-------------//
    assign write_mask     = {{8{write_strobe[3]}}, {8{write_strobe[2]}},
                             {8{write_strobe[1]}}, {8{write_strobe[0]}}};
    assign merged_samples = (window_samples_o & ~write_mask) | (write_data & write_mask);
    assign merged_delay   = (trigger_delay_o & ~write_mask) | (write_data & write_mask);
    assign merged_mode    = (capture_data_mode_o & ~write_mask) | (write_data & write_mask);
    assign samples_valid  = (merged_samples >= 8) && (merged_samples <= 251200) &&
                            (merged_samples[2:0] == 0);

    //-------------输出信号连线-------------//
    assign capture_start  = capture_start_o;
    assign capture_stop   = capture_stop_o;
    assign window_samples = window_samples_o;
    assign trigger_delay  = trigger_delay_o;
    assign capture_raw_adc = capture_raw_adc_o;
    assign capture_data_mode = capture_data_mode_o;
    assign S_AXI_AWREADY  = S_AXI_ARESETN && !write_valid_o && !write_address_pending;
    assign S_AXI_WREADY   = S_AXI_ARESETN && !write_valid_o && !write_data_pending;
    assign S_AXI_BRESP    = write_response_o;
    assign S_AXI_BVALID   = write_valid_o;
    assign S_AXI_ARREADY  = S_AXI_ARESETN && !read_valid_o;
    assign S_AXI_RDATA    = read_data_o;
    assign S_AXI_RRESP    = read_response_o;
    assign S_AXI_RVALID   = read_valid_o;

    //-------------写事务处理区域-------------//
    // 收齐地址和数据后仅提交一次；B响应尚未接收时不接受下一笔写事务。
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            write_address_pending <= 1'b0;
            write_data_pending    <= 1'b0;
            write_address         <= 0;
            write_data            <= 0;
            write_strobe          <= 0;
            write_valid_o         <= 1'b0;
            write_response_o      <= 2'b00;
            session_arguments     <= 192'd0;
            session_sequence      <= 32'd0;
            session_payload_o     <= 232'd0;
            session_request_o     <= 1'b0;
            capture_start_o       <= 1'b0;
            capture_stop_o        <= 1'b0;
            window_samples_o      <= 32'd5000;
            trigger_delay_o       <= 32'd0;
            capture_raw_adc_o     <= 1'b0;
            capture_data_mode_o   <= 32'd0;
        end else begin
            session_request_o <= 1'b0;
            capture_start_o <= 1'b0;
            capture_stop_o  <= 1'b0;
            if (S_AXI_AWREADY && S_AXI_AWVALID) begin
                write_address         <= S_AXI_AWADDR;
                write_address_pending <= 1'b1;
            end
            if (S_AXI_WREADY && S_AXI_WVALID) begin
                write_data         <= S_AXI_WDATA;
                write_strobe       <= S_AXI_WSTRB;
                write_data_pending <= 1'b1;
            end
            if (write_address_pending && write_data_pending) begin
                write_response_o <= 2'b00;
                case (write_address)
                    // 命令位与低字节写使能同时有效才产生单周期脉冲。
                    START_ADDR: begin
                        if (write_strobe[0] && write_data[0]) begin
                            if (capture_busy || !capture_ready) begin
                                write_response_o <= 2'b10;
                            end else begin
                                capture_start_o <= 1'b1;
                            end
                        end
                    end
                    STOP_ADDR: begin
                        capture_stop_o <= write_strobe[0] && write_data[0];
                    end
                    // 全零WSTRB是无操作；拒绝的更新保留原寄存器值。
                    WINDOW_ADDR: begin
                        if (|write_strobe) begin
                            if (capture_busy || !samples_valid ||
                                ((merged_samples != window_samples_o) && !capture_empty)) begin
                                write_response_o <= 2'b10;
                            end else begin
                                window_samples_o <= merged_samples;
                            end
                        end
                    end
                    DELAY_ADDR: begin
                        if (|write_strobe) begin
                            if (capture_busy || ((merged_delay != trigger_delay_o) && !capture_empty)) begin
                                write_response_o <= 2'b10;
                            end else begin
                                trigger_delay_o <= merged_delay;
                            end
                        end
                    end
                    // 停止且旧帧消费完后才能改变格式，避免未读数据被按另一模式解释。
                    MODE_ADDR: begin
                        if (|write_strobe) begin
                            if (capture_busy || (merged_mode > 32'd2) ||
                                ((merged_mode != capture_data_mode_o) && !capture_empty)) begin
                                write_response_o <= 2'b10;
                            end else begin
                                capture_raw_adc_o   <= merged_mode != 0;
                                capture_data_mode_o <= merged_mode;
                            end
                        end
                    end
                    'h18: begin
                        if (write_strobe == 4'hf && write_data >= 1 && write_data <= 3 &&
                            session_busy !== 1'b1 && !session_request_o) begin
                            session_sequence  <= session_sequence + 1'b1;
                            session_payload_o <= {session_sequence + 32'd1, write_data[7:0], session_arguments};
                            session_request_o <= 1'b1;
                        end else write_response_o <= 2'b10;
                    end
                    'h40, 'h44, 'h48, 'h4c, 'h50, 'h54: begin
                        if (session_busy !== 1'b1 && !session_request_o) begin
                            case (write_address)
                                'h40: session_arguments[31:0]    <= (session_arguments[31:0] & ~write_mask) | (write_data & write_mask);
                                'h44: session_arguments[63:32]   <= (session_arguments[63:32] & ~write_mask) | (write_data & write_mask);
                                'h48: session_arguments[95:64]   <= (session_arguments[95:64] & ~write_mask) | (write_data & write_mask);
                                'h4c: session_arguments[127:96]  <= (session_arguments[127:96] & ~write_mask) | (write_data & write_mask);
                                'h50: session_arguments[159:128] <= (session_arguments[159:128] & ~write_mask) | (write_data & write_mask);
                                'h54: session_arguments[191:160] <= (session_arguments[191:160] & ~write_mask) | (write_data & write_mask);
                            endcase
                        end else write_response_o <= 2'b10;
                    end
                    default: write_response_o <= 2'b10;
                endcase
                write_address_pending <= 1'b0;
                write_data_pending    <= 1'b0;
                write_valid_o         <= 1'b1;
            end else if (write_valid_o && S_AXI_BREADY) begin
                write_valid_o <= 1'b0;
            end
        end
    end

    //-------------读事务处理区域-------------//
    // AR握手时锁定当前参数/状态，RREADY反压期间保持同一快照。
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            read_data_o     <= 32'd0;
            read_valid_o    <= 1'b0;
            read_response_o <= 2'b00;
        end else if (S_AXI_ARREADY && S_AXI_ARVALID) begin
            read_data_o     <= 32'd0;
            read_response_o <= 2'b00;
            case (S_AXI_ARADDR)
                START_ADDR, STOP_ADDR: read_data_o <= 32'd0;
                WINDOW_ADDR:          read_data_o <= window_samples_o;
                DELAY_ADDR:           read_data_o <= trigger_delay_o;
                STATUS_ADDR:          read_data_o <= capture_status;
                MODE_ADDR:            read_data_o <= capture_data_mode_o;
                'h1c: read_data_o <= {30'd0, session_request_o, (session_busy === 1'b1)};
                'h20: read_data_o <= 32'h31534553;
                'h24: read_data_o <= session_sequence;
                'h28: read_data_o <= 32'd3;
                'h2c: read_data_o <= 32'd28;
                'h30: read_data_o <= 32'h00000007;
                'h80: read_data_o <= session_response[31:0];
                'h84: read_data_o <= session_response[63:32];
                'h88: read_data_o <= session_response[95:64];
                'h8c: read_data_o <= session_response[127:96];
                'h90: read_data_o <= session_response[159:128];
                'h94: read_data_o <= session_response[191:160];
                'h98: read_data_o <= session_response[223:192];
                'h9c: read_data_o <= session_response[255:224];
                'ha0: read_data_o <= session_response[287:256];
                'ha4: read_data_o <= session_response[319:288];
                'ha8: read_data_o <= session_response[351:320];
                'hac: read_data_o <= session_response[383:352];
                'hb0: read_data_o <= session_response[415:384];
                'hb4: read_data_o <= session_response[447:416];
                'hb8: read_data_o <= session_response[479:448];
                'hbc: read_data_o <= session_response[511:480];
                'hc0: read_data_o <= session_response[543:512];
                'hc4: read_data_o <= session_response[575:544];
                'hc8: read_data_o <= session_response[607:576];
                'hcc: read_data_o <= session_response[639:608];
                'hd0: read_data_o <= session_response[671:640];
                'hd4: read_data_o <= session_response[703:672];
                'hd8: read_data_o <= session_response[735:704];
                'hdc: read_data_o <= session_response[767:736];
                'he0: read_data_o <= session_response[799:768];
                'he4: read_data_o <= session_response[831:800];
                'he8: read_data_o <= session_response[863:832];
                'hec: read_data_o <= session_response[895:864];
                default:              read_response_o <= 2'b10;
            endcase
            read_valid_o <= 1'b1;
        end else if (read_valid_o && S_AXI_RREADY) begin
            read_valid_o <= 1'b0;
        end
    end
    // synthesis translate_off
    initial begin
        if (C_S_AXI_DATA_WIDTH != 32 || C_S_AXI_ADDR_WIDTH < 5) begin
            $fatal(1, "Window registers require 32-bit data and at least 5 address bits");
        end
    end
    // synthesis translate_on
endmodule
