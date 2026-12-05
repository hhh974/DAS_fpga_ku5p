
`timescale 1 ns / 1 ps

    module axi_lite_reg #
    (


        // Parameters of Axi Slave Bus Interface S00_AXI
        parameter integer C_S00_AXI_DATA_WIDTH  = 32,
        parameter integer C_S00_AXI_ADDR_WIDTH  = 12
    )
    (
    output  wire                                 capture_start               ,
    output  wire                                 capture_stop                ,


        // Ports of Axi Slave Bus Interface S00_AXI
    input   wire                                 s00_axi_aclk                ,
    input   wire                                 s00_axi_aresetn             ,
    input   wire [C_S00_AXI_ADDR_WIDTH-1 : 0]    s00_axi_awaddr              ,
    input   wire [2 : 0]                         s00_axi_awprot              ,
    input   wire                                 s00_axi_awvalid             ,
    output  wire                                 s00_axi_awready             ,
    input   wire [C_S00_AXI_DATA_WIDTH-1 : 0]    s00_axi_wdata               ,
    input   wire [(C_S00_AXI_DATA_WIDTH/8)-1 : 0] s00_axi_wstrb               ,
    input   wire                                 s00_axi_wvalid              ,
    output  wire                                 s00_axi_wready              ,
    output  wire [1 : 0]                         s00_axi_bresp               ,
    output  wire                                 s00_axi_bvalid              ,
    input   wire                                 s00_axi_bready              ,
    input   wire [C_S00_AXI_ADDR_WIDTH-1 : 0]    s00_axi_araddr              ,
    input   wire [2 : 0]                         s00_axi_arprot              ,
    input   wire                                 s00_axi_arvalid             ,
    output  wire                                 s00_axi_arready             ,
    output  wire [C_S00_AXI_DATA_WIDTH-1 : 0]    s00_axi_rdata               ,
    output  wire [1 : 0]                         s00_axi_rresp               ,
    output  wire                                 s00_axi_rvalid              ,
    input   wire                                 s00_axi_rready              ,
    output  wire [31:0]                          window_samples              ,
    output  wire [31:0]                          trigger_delay               ,
    input   wire                                 capture_busy                ,
    input   wire                                 capture_ready               ,
    input   wire                                 capture_empty               ,
    input   wire [31:0]                          capture_status              ,
    output  wire                                 capture_raw_adc , // 模式输出
    output wire                                  session_request             , // 命令提交脉冲
    output wire [231:0]                          session_payload             , // 操作和会话载荷
    input  wire                                  session_busy                , // 完整跨域往返尚未完成
    input  wire [895:0]                          session_response            , // 完整返回快照
    output wire [31:0]                          capture_data_mode             // 完整模式选择
    );
// AXI-Lite从接口和窗口控制端口的一对一直通包装。
    axi_lite_reg_slave_lite_v1_0_S00_AXI # (
        .C_S_AXI_DATA_WIDTH       (C_S00_AXI_DATA_WIDTH              ),
        .C_S_AXI_ADDR_WIDTH       (C_S00_AXI_ADDR_WIDTH              )
    ) axi_lite_reg_slave_lite_v1_0_S00_AXI_inst (
        .session_request          (session_request                   ),
        .session_payload          (session_payload                   ),
        .session_busy             (session_busy                      ),
        .session_response         (session_response                  ),
        .capture_data_mode        (capture_data_mode                 ),
        .capture_start            (capture_start                     ),
        .window_samples           (window_samples                    ),
        .trigger_delay            (trigger_delay                     ),
        .capture_busy             (capture_busy                      ),
        .capture_ready            (capture_ready                     ),
        .capture_empty            (capture_empty                     ),
        .capture_status           (capture_status                    ),
        .capture_raw_adc          (capture_raw_adc                   ),
        .capture_stop             (capture_stop                      ),
        .S_AXI_ACLK               (s00_axi_aclk                      ),
        .S_AXI_ARESETN            (s00_axi_aresetn                   ),
        .S_AXI_AWADDR             (s00_axi_awaddr                    ),
        .S_AXI_AWPROT             (s00_axi_awprot                    ),
        .S_AXI_AWVALID            (s00_axi_awvalid                   ),
        .S_AXI_AWREADY            (s00_axi_awready                   ),
        .S_AXI_WDATA              (s00_axi_wdata                     ),
        .S_AXI_WSTRB              (s00_axi_wstrb                     ),
        .S_AXI_WVALID             (s00_axi_wvalid                    ),
        .S_AXI_WREADY             (s00_axi_wready                    ),
        .S_AXI_BRESP              (s00_axi_bresp                     ),
        .S_AXI_BVALID             (s00_axi_bvalid                    ),
        .S_AXI_BREADY             (s00_axi_bready                    ),
        .S_AXI_ARADDR             (s00_axi_araddr                    ),
        .S_AXI_ARPROT             (s00_axi_arprot                    ),
        .S_AXI_ARVALID            (s00_axi_arvalid                   ),
        .S_AXI_ARREADY            (s00_axi_arready                   ),
        .S_AXI_RDATA              (s00_axi_rdata                     ),
        .S_AXI_RRESP              (s00_axi_rresp                     ),
        .S_AXI_RVALID             (s00_axi_rvalid                    ),
        .S_AXI_RREADY             (s00_axi_rready                    )
    );

    endmodule
