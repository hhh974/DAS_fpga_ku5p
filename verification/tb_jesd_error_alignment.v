`timescale 1ns/1ps
module tb_jesd_error_alignment;
    reg clk=0;
    always #2 clk=~clk;
    reg [127:0] data=0;
    reg [15:0] early_error=0;
    reg valid=0;
    wire [15:0] error;
    wire data_valid;
    wire [13:0] x_early,x_late,y_early,y_late;
    reg [15:0] expected_error[0:63];
    reg [127:0] expected_data[0:63];
    integer cycle=0,index,tag;
    reg [15:0] sample_word;
    jesd_rx_unpack dut (
        .I_clk(clk),.I_rx_tdata(data),.I_rx_tvalid(valid),.I_frame_error(early_error),
        .O_sample_error(error),.O_data_valid(data_valid),.O_cha_s0(x_early),.O_cha_s1(x_late),
        .O_chb_s0(y_early),.O_chb_s1(y_late)
    );
    initial begin
        for(index=0;index<64;index=index+1) begin
            expected_error[index]=(index>=4 && index<20) ? (16'h1 << (index-4)) : 0;
            for(tag=0;tag<8;tag=tag+1) begin
                sample_word=(index*8+tag)<<2;
                expected_data[index][tag*16+:16]={sample_word[7:0],sample_word[15:8]};
            end
        end
        for(index=0;index<40;index=index+1) begin
            @(negedge clk);
            data=expected_data[index];early_error=expected_error[index+1];
            valid=(index%5!=0); // 无valid的周期也必须推进错误流水
            @(posedge clk);#0.1;
            if(index>=2) begin
                if(error!==expected_error[index-1]) $fatal(1,"JESD error alignment index=%0d",index);
                if(x_early!==(index-1)*8 || x_late!==(index-1)*8+1 ||
                   y_early!==(index-1)*8+2 || y_late!==(index-1)*8+3)
                    $fatal(1,"JESD sample mapping");
                if(data_valid!==((index-1)%5!=0)) $fatal(1,"JESD valid latency");
            end
        end
        $display("PASS JESD all 16 byte-error bits, one-cycle advance, two-stage unpack, valid gaps");
        $finish;
    end
endmodule
