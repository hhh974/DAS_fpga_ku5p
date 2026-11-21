`timescale 1ns / 1ps

module config_write(
    input                               reset                      ,
    input                               clk                        ,
    input                               config_start               ,
    output reg           [  31: 0]      config_wr_data             ,
    output reg           [  11: 0]      config_wr_addr             ,
    output reg                          config_wr_start            ,
    input                               config_wr_finish            
    );
localparam   cnt_addr=4;    
    
wire [11:0] addr1 = 12'h03C; 
wire [11:0] addr2 = 12'h074;  
wire [11:0] addr3 = 12'h078; 
wire [11:0] addr4 = 12'h020;  
wire [11:0] addr5 = 12'h020;

wire [31:0] data1 = 32'h03_03_1F_01; // 
wire [31:0] data2 = 32'h000F0F01;  // 
wire [31:0] data3 = 32'h00010100; // 
wire [31:0] data4 = 32'h00000001;  // 0x018: Test mode = Normal operation
wire [31:0] data5 = 32'h00000000;
//wire [31:0] data5 = 32'h00000001; // 0x020: Octets per Frame F=2
//wire [31:0] data6 = 32'h0000001F; // 0x024: Frames per Multiframe K=32
//wire [31:0] data7 = 32'h0000000F;  // 0x028: Lanes in use
//wire [31:0] data8 = 32'h00000001; // 0x02C: Device subclass 1
//wire [31:0] data9 = 32'h00000000; // 0x030: Rx buffer delay
//wire [31:0] data10 = 32'h00000000; // 0x034: Error reporting via ~sync   
//wire [31:0] data11 = 32'h00000001; // 0x04: Write reset

reg [2:0]       c_state,n_state;   
// reg [31:0]      config_wr_data;
// reg [11:0]      config_wr_addr;
// reg             config_wr_start;  
parameter 	     idle       =0,
                 send       =1,
                 send_over   =2;
reg         first_config;
reg         first_config_flag;    
reg [3:0]   addr_cnt;
                              
                            
always @(posedge clk)                      
if(reset) 
    first_config_flag <= 1'b0;                    
else if(c_state[send])
    first_config_flag <= 1'b1; // if config finished, the flag is 1  
else
    first_config_flag <= first_config_flag;   
       
always @(posedge clk)
    if(reset) 
        first_config <= 1'b0;
    else 
        first_config <= ((config_start)& (~first_config_flag));         
                
always @(posedge clk)
    if(reset) 
        c_state <= 3'h1;
    else 
        c_state <= n_state;                                      

always @(*)
    begin
        n_state <= 3'h0;
        case(1'b1)//synthesis parallel_case
            c_state[idle]:
                if(first_config) 
                    n_state[send] <= 1'b1;
                else
                    n_state[idle] <= 1'b1;
            c_state[send]:
                if(config_wr_finish)
                    n_state[send_over] <= 1'b1;
               else 
                    n_state[send] <= 1'b1;
            c_state[send_over]:
                if(addr_cnt==cnt_addr)
                    n_state[idle] <= 1'b1;
                else
                    n_state[send] <= 1'b1;
            default: n_state[idle] <= 1'b1;
        endcase
    end
    
always @(posedge clk)                      
    if(reset) 
        addr_cnt <= 4'h0;    
    else if(c_state[idle])
        addr_cnt <= 4'h0;               
    else if(c_state[send_over])
        addr_cnt <= addr_cnt + 1'b1; // if config finished, the flag is 1  
    else
        addr_cnt <= addr_cnt;   

always @(posedge clk)
    if(reset)
        config_wr_data <= 32'h0;
    else
        case({c_state[send], addr_cnt})
            5'b10000:   config_wr_data <= data1;
            5'b10001:   config_wr_data <= data2;
            5'b10010:   config_wr_data <= data3;
            5'b10011:   config_wr_data <= data4;
            5'b10100:   config_wr_data <= data5;
//            5'b10101:   config_wr_data <= data6;
//            5'b10110:   config_wr_data <= data7;
//            5'b10111:   config_wr_data <= data8;
//            5'b11000:   config_wr_data <= data9;
//            5'b11001:   config_wr_data <= data10;
//            5'b11010:   config_wr_data <= data11;
            default:    config_wr_data <= 32'h0;
        endcase
        
always @(posedge clk)
    if(reset)
        config_wr_addr <= 12'h0;
    else
        case({c_state[send], addr_cnt})
            5'b10000:   config_wr_addr <= addr1;
            5'b10001:   config_wr_addr <= addr2;
            5'b10010:   config_wr_addr <= addr3;
            5'b10011:   config_wr_addr <= addr4;
            5'b10100:   config_wr_addr <= addr5;
//            5'b10101:   config_wr_addr <= addr6;
//            5'b10110:   config_wr_addr <= addr7;
//            5'b10111:   config_wr_addr <= addr8;
//            5'b11000:   config_wr_addr <= addr9;
//            5'b11001:   config_wr_addr <= addr10;
//            5'b11010:   config_wr_addr <= addr11;
            default:    config_wr_addr <= 12'h0;
        endcase            
        
always @(posedge clk)                      
    if(reset) 
        config_wr_start <= 1'b0;                    
    else if(c_state[send])
        config_wr_start <= 1'b1; // if config finished, the flag is 1  
    else
        config_wr_start <= 1'b0;           
            
endmodule