`timescale 1ns/1ps
// 真实FDMA和AXI RAM；FIFO只模拟可用拍数，以独立制造永久断供。
module tb_fdma_response_error;
    reg clk=0,rstn=0,source_fault=0,accept_gate=1;
    always #1.667 clk=~clk;
    integer available=0,read_count=0,b_count=0,aw_count=0,scenario=0;
    integer error_burst=-1,cycles=0;
    wire [31:0] data_addr,fdma_addr,awaddr,produced;
    wire [15:0] data_size,fdma_size;
    wire [255:0] data_word,fdma_word,wdata;
    wire data_req,data_valid,data_busy,data_ready,data_error;
    wire fdma_req,fdma_valid,fdma_busy,fdma_ready,fdma_error;
    wire fifo_read,timeout,write_error;
    wire [1:0] state;
    wire [63:0] total;
    wire [7:0] awlen;
    wire awvalid,awready,wvalid,wready,wlast,bvalid,bready;
    wire [31:0] written;
    reg meta_req=0,meta_valid=0;
    wire meta_busy,meta_ready,meta_error;
    wire [1:0] response = (b_count==error_burst) ? 2'b10 : 2'b00;
    wire [255:0] fifo_data={224'h112233445566778899aabbccddeeff,read_count[31:0]};
    fdma_frame_wr #(.FRAME_BEATS(625),.N_FRAMES(3),.FRAME_BASE(32'h00100000),.STALL_CYCLES(10000)) writer (
        .clk(clk),.rstn(rstn),.source_fault(source_fault),.cfg_apply(1'b0),.cfg_frame_beats(16'd625),
        .fifo_dout(fifo_data),.fifo_empty(read_count>=available),.fifo_rd_en(fifo_read),
        .frame_wr_cnt(produced),.produced_total(total),.write_timeout(timeout),.state_debug(state),
        .fdma_waddr(data_addr),.fdma_wsize(data_size),.fdma_wareq(data_req),
        .fdma_wdata(data_word),.fdma_wvalid(data_valid),.fdma_wbusy(data_busy),.fdma_wready(data_ready),
        .fdma_werror(data_error),.write_error(write_error)
    );
    fdma_write_arbiter arbiter (
        .clk(clk),.rstn(rstn),.data_waddr(data_addr),.data_wsize(data_size),.data_wareq(data_req),
        .data_wdata(data_word),.data_wvalid(data_valid),.data_wbusy(data_busy),.data_wready(data_ready),
        .data_werror(data_error),.meta_waddr(32'h20),.meta_wareq(meta_req),.meta_wdata(256'h1234),
        .meta_wvalid(meta_valid),.meta_wbusy(meta_busy),.meta_wready(meta_ready),.meta_werror(meta_error),
        .fdma_waddr(fdma_addr),.fdma_wsize(fdma_size),.fdma_wareq(fdma_req),.fdma_wdata(fdma_word),
        .fdma_wvalid(fdma_valid),.fdma_wbusy(fdma_busy),.fdma_wready(fdma_ready),.fdma_werror(fdma_error)
    );
    ui_FDMA #(.M_AXI_BUSRT_LEN(256),.M_AXI_OUTSTANDING(2)) fdma (
        .I_fdma_waddr(fdma_addr),.I_fdma_wsize(fdma_size),.I_fdma_wareq(fdma_req&&accept_gate),
        .I_fdma_wdata(fdma_word),.I_fdma_wvalid(fdma_valid),.O_fdma_wbusy(fdma_busy),
        .O_fdma_wready(fdma_ready),.O_fdma_werror(fdma_error),
        .I_fdma_raddr(32'd0),.I_fdma_rsize(16'd0),.I_fdma_rareq(1'b0),.I_fdma_rready(1'b0),
        .M_AXI_ACLK(clk),.M_AXI_ARESETN(rstn),
        .M_AXI_AWADDR(awaddr),.M_AXI_AWLEN(awlen),.M_AXI_AWVALID(awvalid),.M_AXI_AWREADY(awready),
        .M_AXI_WDATA(wdata),.M_AXI_WLAST(wlast),.M_AXI_WVALID(wvalid),.M_AXI_WREADY(wready),
        .M_AXI_BID(1'b0),.M_AXI_BRESP(response),.M_AXI_BVALID(bvalid),.M_AXI_BREADY(bready),
        .M_AXI_ARREADY(1'b0),.M_AXI_RID(1'b0),.M_AXI_RDATA(256'd0),.M_AXI_RRESP(2'b00),
        .M_AXI_RLAST(1'b0),.M_AXI_RVALID(1'b0)
    );
    axi_slave_ram #(.MEM_WORDS(1024)) ram (
        .clk(clk),.rstn(rstn),.s_awaddr(awaddr),.s_awlen(awlen),.s_awvalid(awvalid),.s_awready(awready),
        .s_wdata(wdata),.s_wlast(wlast),.s_wvalid(wvalid),.s_wready(wready),
        .s_bvalid(bvalid),.s_bready(bready),.s_araddr(32'd0),.s_arlen(8'd0),.s_arvalid(1'b0),
        .s_rready(1'b0),.wr_beat_cnt(written)
    );
    always @(posedge clk) begin
        if(!rstn) begin read_count<=0;b_count<=0;aw_count<=0;cycles<=0;end
        else begin
            cycles<=cycles+1;
            if(fifo_read) read_count<=read_count+1;
            if(bvalid&&bready) b_count<=b_count+1;
            if(awvalid&&awready) begin
                aw_count<=aw_count+1;
                if({1'b0,awaddr[11:0]}+((awlen+1)*32)>4096) $fatal(1,"4K burst crossing");
            end
            if(produced!=0 && (written!=625 || b_count!=aw_count || fdma_busy))
                $fatal(1,"Published before all write responses");
            if(scenario==5 && data_error) $fatal(1,"Metadata error attributed to data owner");
        end
    end
    task reset_case;
        input integer which;
        begin
            @(negedge clk);rstn=0;available=0;source_fault=0;accept_gate=1;
            meta_req=0;meta_valid=0;error_burst=-1;scenario=which;
            repeat(12) @(negedge clk);rstn=1;
        end
    endtask
    task finish_bad;
        begin
            wait(!fdma_busy && state==0);repeat(12) @(negedge clk);
            if(produced!=0 || total!=0 || timeout || written!=625 || aw_count!=b_count)
                $fatal(1,"Bad frame drain scenario=%0d W=%0d B=%0d AW=%0d P=%0d",scenario,written,b_count,aw_count,produced);
        end
    endtask
    initial begin
        reset_case(0);available=625;wait(produced==1);
        repeat(12) @(negedge clk);
        if(b_count!=5 || written!=625) $fatal(1,"Normal default frame");
        reset_case(1);error_burst=0;available=140;
        wait(write_error);finish_bad(); // 第一burst失败；只有140个真实拍，余下485拍补零
        if(read_count!=140) $fatal(1,"Fault did not consume available FIFO prefix");
        reset_case(2);error_burst=4;available=625;
        wait(write_error);finish_bad(); // 最后B应答错误也必须阻止P
        reset_case(3);accept_gate=0;available=4;wait(data_req);
        @(negedge clk);source_fault=1;
        repeat(10) begin @(negedge clk);if(!data_req) $fatal(1,"Cancelled promised request");end
        accept_gate=1;wait(fdma_busy);finish_bad();
        reset_case(4);source_fault=1;available=4;
        wait(read_count==4);repeat(12) @(negedge clk);
        if(data_req || written!=0 || produced!=0) $fatal(1,"Pre-request FIFO discard failed");
        reset_case(5);error_burst=0;meta_req=1;
        wait(meta_busy);@(negedge clk);meta_req=0;meta_valid=1;
        @(posedge clk);while(!meta_ready) @(posedge clk);
        @(negedge clk);meta_valid=0;
        wait(meta_error);wait(!meta_busy);repeat(12) @(negedge clk);
        if(written!=1 || produced!=0) $fatal(1,"Metadata transaction length");
        $display("PASS real FDMA: first/final B errors, 625-beat zero drain, held request, idle discard, owner routing");
        $finish;
    end
    initial begin #1000000;$fatal(1,"FDMA response watchdog scenario=%0d state=%0d busy=%0d W=%0d B=%0d AW=%0d P=%0d meta=%0d/%0d/%0d",scenario,state,fdma_busy,written,b_count,aw_count,produced,meta_req,meta_valid,meta_ready);end
endmodule
