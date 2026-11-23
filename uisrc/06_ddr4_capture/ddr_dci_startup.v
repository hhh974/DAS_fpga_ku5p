`timescale 1ns / 1ps

// DDR4 上电顺序：先复位 DCI，再等待阻抗校准锁定，最后释放 MIG 的高有效复位。
// 使用板载独立 100 MHz 时钟，不能使用尚在复位中的 MIG ui_clk。
// Bank 65 配置复用引脚的 DCI 要求见 AMD UG571，接口约定见 spec/ddr_dci_startup_spec.md。
module ddr_dci_startup (
    input  wire        clk_ref   , // 板载 100 MHz，配置结束后持续运行
    output wire        mig_reset   // 高有效，连接 DDR4 sys_rst
);

    //-------------上电保持与校准状态-------------//
    // 前 32 个参考时钟上升沿保持 DCI 复位；100 MHz 下约 320 ns，不少于 310 ns。
    reg         [4:0]  reset_count = 5'd0;
    reg                reset_dci   = 1'b1;
    wire               locked_dci;
    (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *)
    reg         [2:0]  locked_sync = 3'b000;

    //-------------DCI 原语-------------//
    DCIRESET u_dcirst (
        .RST           (reset_dci ),
        .LOCKED        (locked_dci)
    );

    //-------------启动复位脉冲-------------//
    // 饱和计数只产生一次启动脉冲，不周期性打断已经完成训练的 DDR4。
    always @(posedge clk_ref) begin
        if (reset_count == 5'd31) begin
            reset_dci   <= 1'b0;
        end else begin
            reset_count <= reset_count + 5'd1;
        end
    end

    //-------------锁定反馈同步-------------//
    // LOCKED 为原语的异步状态，三级触发器确认后才允许 MIG 开始初始化。
    always @(posedge clk_ref) begin
        if (reset_dci) begin
            locked_sync <= 3'b000;
        end else begin
            locked_sync <= {locked_sync[1:0], locked_dci};
        end
    end

    assign mig_reset = reset_dci || !locked_sync[2];

endmodule
