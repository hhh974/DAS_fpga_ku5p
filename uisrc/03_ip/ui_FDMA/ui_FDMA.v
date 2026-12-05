/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2023/03/23
*Module Name:
*File Name:
*Description: 
*The reference demo provided by Milianke is only used for learning. 
*We cannot ensure that the demo itself is free of bugs, so users 
*should be responsible for the technical problems and consequences
*caused by the use of their own products.
*Copyright: Copyright (c) MiLianKe
*All rights reserved.
*Revision: 4.5
*Signal description
*1) I_ input
*2) O_ output
*3) IO_ input output
*4) S_ system internal signal
*5) _n activ low
*6) _dg debug signal 
*7) _r delay or register
*8) _s state mechine
*********************************************************************/

/*********uiFDMA(AXI-FAST DMA Controller)基于AXI总线的自定义内存控制器***********
--1.代码简洁，占用极少逻辑资源，代码结构清晰，逻辑设计严谨，读写对称
--2.fdma控制信号，简化了AXI总线的控制，根据I_fdma_wsize和I_fdma_rsize可以自动完成AXI总线的控制，完成数据的搬运
--3版本号说明
--1.0 初次发布
--2.0 修改型号定义，解决1.0版本中，last信号必须连续前一个valid的bug
--3.0 修改,AXI-burst最大burst 256
--3.1 修改可以设置AXI burst长度
--3.2 解决3.1版本中，当总的burst长度是奇数的时候出现错误，修改端口命名规则，设置I代表了输入信号，O代表了输出信号
--3.3 读通道增加背靠背burst机制
--4.0 简单优化
--4.1 简单优化
--4.2 增加复位，解决启动后再次复位问题部分信号不能有效初始化
--4.3 增加内部缓冲FIFO，支持I_fdma_wready=0和I_fdma_rready=0的情况下的正常通信
--4.4 信号方向调整: 写通道 I_fdma_wvalid(用户->FDMA) O_fdma_wready(FDMA->用户)
--                    读通道 O_fdma_rvalid(FDMA->用户) I_fdma_rready(用户->FDMA)
--                    更符合AXI-Stream从设备视角的命名规范
--5.0 数据全部走FIFO: 写通道 用户数据→WFIFO→AXI, 读通道 AXI数据→RFIFO→用户
--                    不再做直通旁路，FIFO天然提供反压隔离，逻辑更简洁
--5.1 增加outstanding功能，增加4k boundary功能
*********************************************************************/
module	ui_FDMA
#(
	parameter	M_AXI_ID_WIDTH		=	1,		//ID位宽，demo中没用到
	parameter	M_AXI_ID			=	0,		//ID，demo中没用到
	parameter	M_AXI_ADDR_WIDTH	=	32,		//内存地址位宽
	parameter	M_AXI_DATA_WIDTH	=	256,	//AXI总线的数据位宽
	parameter	M_AXI_BUSRT_LEN		=	128,	//AXI总线的burst大小，本设计最大支持256
	parameter	M_AXI_OUTSTANDING	=	4		//读写通道outstanding在途事务深度
)
(
	input	wire	[M_AXI_ADDR_WIDTH-1:0]		I_fdma_waddr,	//FDMA写通道地址
	input	wire								I_fdma_wareq,	//FDMA写通道请求
	input	wire	[15:0]						I_fdma_wsize,	//FDMA写通道一次FDMA的传输大小
	output	wire								O_fdma_wbusy,	//FDMA处于BUSY状态，AXI总线正在写操作

	input	wire	[M_AXI_DATA_WIDTH-1:0]		I_fdma_wdata,	//FDMA写数据
	input	wire								I_fdma_wvalid,	//FDMA写数据有效(用户->FDMA)
	output	wire								O_fdma_wready,	//FDMA写准备好，用户可以写数据(FDMA->用户)

	input	wire	[M_AXI_ADDR_WIDTH-1:0]		I_fdma_raddr,	//FDMA读通道地址
	input	wire								I_fdma_rareq,	//FDMA读通道请求
	input	wire	[15:0]						I_fdma_rsize,	//FDMA读通道一次FDMA的传输大小
	output	wire								O_fdma_rbusy,	//FDMA处于BUSY状态，AXI总线正在读操作

	output	wire	[M_AXI_DATA_WIDTH-1:0]		O_fdma_rdata,	//FDMA读数据
	output	wire								O_fdma_rvalid,	//FDMA读有效(FDMA->用户)
	input	wire								I_fdma_rready,	//FDMA读准备好，用户可以读数据(用户->FDMA)

//以下为AXI总线信号
	input	wire								M_AXI_ACLK,
	input	wire								M_AXI_ARESETN,
	output	wire	[M_AXI_ID_WIDTH-1:0]		M_AXI_AWID,
	output	wire	[M_AXI_ADDR_WIDTH-1:0]		M_AXI_AWADDR,
	output	wire	[7 : 0]						M_AXI_AWLEN,
	output	wire	[2 : 0]						M_AXI_AWSIZE,
	output	wire	[1 : 0]						M_AXI_AWBURST,
	output	wire								M_AXI_AWLOCK,
	output	wire	[3 : 0]						M_AXI_AWCACHE,
	output	wire	[2 : 0]						M_AXI_AWPROT,  
	output	wire	[3 : 0]						M_AXI_AWQOS,
	output	wire								M_AXI_AWVALID,
	input	wire								M_AXI_AWREADY,

	output	wire	[M_AXI_DATA_WIDTH-1:0]		M_AXI_WDATA,
	output	wire	[M_AXI_DATA_WIDTH/8-1:0]	M_AXI_WSTRB,
	output	wire								M_AXI_WLAST, 			
	output	wire								M_AXI_WVALID,
	input	wire								M_AXI_WREADY,

	input	wire	[M_AXI_ID_WIDTH-1:0]		M_AXI_BID,
	input	wire	[1 : 0]						M_AXI_BRESP,
	input	wire								M_AXI_BVALID,
	output	wire								M_AXI_BREADY, 

	output	wire	[M_AXI_ID_WIDTH-1:0]		M_AXI_ARID,	 
	output	wire	[M_AXI_ADDR_WIDTH-1:0]		M_AXI_ARADDR,	 	
	output	wire	[7 : 0]						M_AXI_ARLEN,	 
	output	wire	[2 : 0]						M_AXI_ARSIZE,	 
	output	wire	[1 : 0]						M_AXI_ARBURST,	 
	output	wire								M_AXI_ARLOCK,	 
	output	wire	[3 : 0]						M_AXI_ARCACHE,	 
	output	wire	[2 : 0]						M_AXI_ARPROT,	 
	output	wire	[3 : 0]						M_AXI_ARQOS,	 	   
	output	wire								M_AXI_ARVALID,	 
	input	wire								M_AXI_ARREADY,

	input	wire	[M_AXI_ID_WIDTH-1:0]		M_AXI_RID,	 
	input	wire	[M_AXI_DATA_WIDTH-1:0]		M_AXI_RDATA,	 
	input	wire	[1 : 0]						M_AXI_RRESP,	 
	input	wire								M_AXI_RLAST,	 
	input	wire								M_AXI_RVALID,    
	output	wire								M_AXI_RREADY,
    output wire                             O_fdma_werror // 本事务非OKAY应答，保持至下一请求接单
);

//计算数据位宽
function integer clogb2 (input integer bit_depth);
begin
	for(clogb2=0; bit_depth>0; clogb2=clogb2+1)
		bit_depth = bit_depth >> 1;
end
endfunction

//fdma axi write----------------------------------------------
//AXI总线字节宽度与outstanding队列指针位宽
localparam	AXI_BYTES	=	M_AXI_DATA_WIDTH/8;	//AXI总线数据字节宽度
localparam	ADDR_LSB	=	clogb2(AXI_BYTES - 1);	//AXI字节地址最低有效位(beat地址对齐)
localparam	PTR_WIDTH	=	M_AXI_OUTSTANDING > 1 ? clogb2(M_AXI_OUTSTANDING - 1) : 1; //burst长度队列指针位宽

//参数合法性检查
initial begin
	if(M_AXI_BUSRT_LEN > 256 || M_AXI_BUSRT_LEN == 0)
		$error("M_AXI_BUSRT_LEN must less than 256");
	if(M_AXI_OUTSTANDING < 1)
		$error("M_AXI_OUTSTANDING must be at least 1");
end

//fdma axi write----------------------------------------------
reg		[M_AXI_ADDR_WIDTH-1:0]	axi_awaddr;		//AXI4写地址
reg								axi_awvalid;	//AXI4写地址有效
reg								axi_wvalid;		//AXI4写数据有效
reg		[8:0]					w_burst_cnt;	//每次axi写burst的节拍计数器
reg								fdma_wstart_locked;	//FDMA写传输进行中，lock住，用于时序控制
reg								fdma_wdata_done;	//写数据发送完成，等待全部AXI写响应返回
reg		[15:0]					fdma_wleft_cnt;	//fdma的写数据计数器，记录一次FDMA剩余需要传输的数据数量

wire							w_next;			//当valid ready信号都有效，代表AXI4写数据传输有效
wire							aw_next;		//AXI4写地址握手成功
wire							b_next;			//AXI4写响应握手成功
wire							axi_wlast;		//AXI4写LAST信号
wire	[15:0]					axi_wburst_size;	//axi写传输的地址长度计算
wire							fdma_wend;		//本次FDMA写传输结束标志
wire							fdma_wstart;	//FDMA写传输启动脉冲，保持1个M_AXI_ACLK时钟周期
//4K boundary：写burst长度约束相关信号
wire	[12:0]					w_4k_remain;	//当前地址距离下一个4K边界的剩余字节数
wire	[12:0]					w_4k_beats;		//4K边界内剩余可传输的beat数
wire	[15:0]					w_burst_lim;	//受剩余数据量和最大burst长度限制的本次传输长度
wire	[15:0]					w_burst_len;	//当前axi写burst长度(剩余量/最大burst/4K边界三者取最小)
reg		[15:0]					w_burst_remain;	//一次FDMA剩余未发起axi传输的数据数量
//outstanding：写在途事务管理相关信号
reg		[8:0]					w_mem[0:M_AXI_OUTSTANDING-1];	//在途burst长度缓存队列
reg		[PTR_WIDTH-1:0]			w_wptr;			//burst长度队列写指针
reg		[PTR_WIDTH-1:0]			w_rptr;			//burst长度队列读指针
reg		[PTR_WIDTH:0]			w_outstanding;	//在途写事务数(AW已发出未收到B响应)
reg		[PTR_WIDTH:0]			w_credit;		//在途写burst数(AW已发出但数据未发完)

//AXI4 write addr channel ------------------------------------
assign	M_AXI_AWID		=	M_AXI_ID;	//写地址ID，用来标志一组写信号,M_AXI_ID是通过参数接口定义
assign	M_AXI_AWADDR	=	axi_awaddr;
assign	M_AXI_AWLEN		=	w_burst_len - 1;	//AXI4 burst的长度
assign	M_AXI_AWSIZE	=	clogb2(AXI_BYTES - 1);
assign	M_AXI_AWBURST	=	2'b01;	//AXI4的burst类型INCR模式，地址递增
assign	M_AXI_AWLOCK	=	1'b0;
assign	M_AXI_AWCACHE	=	4'b0010;	//不使用cache,不使用buffer
assign	M_AXI_AWPROT	=	3'h0;
assign	M_AXI_AWQOS		=	4'h0;
assign	M_AXI_AWVALID	=	axi_awvalid;
//AXI4 write data channel ------------------------------------
assign	M_AXI_WDATA		=	I_fdma_wdata;
assign	M_AXI_WSTRB		=	{AXI_BYTES{1'b1}};	//设置所有的WSTRB为1代表传输的所有数据有效
assign	M_AXI_WLAST		=	axi_wlast;
assign	M_AXI_WVALID	=	axi_wvalid & I_fdma_wvalid;	//写数据有效，这里必须设置I_fdma_wvalid有效
//AXI4 write response channel --------------------------------
assign	M_AXI_BREADY	=	1'b1;
//fdma write interface ---------------------------------------
assign	O_fdma_wready		=	axi_wvalid & M_AXI_WREADY;	//AXI正在接收数据时通知用户可以写入
assign	O_fdma_wbusy		=	fdma_wstart_locked;	//FDMA写忙标志

assign	w_next			=	M_AXI_WVALID & M_AXI_WREADY;
assign	aw_next			=	M_AXI_AWVALID & M_AXI_AWREADY;
assign	b_next			=	M_AXI_BVALID & M_AXI_BREADY;
// 错误立即反馈并锁存，最后一个B应答也不能与busy下降之间形成盲区。
reg write_error_locked;
assign O_fdma_werror = write_error_locked || (b_next && M_AXI_BRESP != 2'b00);
always @(posedge M_AXI_ACLK) begin
    if (!M_AXI_ARESETN)
        write_error_locked <= 1'b0;
    else if (b_next && M_AXI_BRESP != 2'b00)
        write_error_locked <= 1'b1;
    else if (fdma_wstart)
        write_error_locked <= 1'b0;
end
assign	axi_wlast		=	M_AXI_WVALID && (w_burst_cnt == w_mem[w_rptr] - 1);	//根据队列缓存的burst长度产生LAST
assign	axi_wburst_size	=	w_burst_len * AXI_BYTES;
assign	fdma_wend		=	w_next && (fdma_wleft_cnt == 1);	//当最后一个数据的时候，产生fdma_wend信号代表本次fdma传输结束
//fdma write start control------------------------------------
assign	fdma_wstart		=	fdma_wstart_locked == 1'b0 && I_fdma_wareq == 1'b1 && I_fdma_wsize != 0;

//4K boundary burst len caculate -----------------------------
//AXI4协议规定单次burst不能跨越4K地址边界，因此每次发起burst前，用当前地址计算
//距离4K边界的剩余空间，与剩余数据量、最大burst长度三者取最小值作为本次burst长度
assign	w_4k_remain		=	13'h1000 - {1'b0, axi_awaddr[11:0]};
assign	w_4k_beats		=	w_4k_remain >> ADDR_LSB;
assign	w_burst_lim		=	(w_burst_remain < M_AXI_BUSRT_LEN) ? w_burst_remain : M_AXI_BUSRT_LEN;
assign	w_burst_len		=	(w_burst_lim < {3'd0, w_4k_beats}) ? w_burst_lim : {3'd0, w_4k_beats};

//写数据发完后继续保持busy，直到所有AXI写响应返回，避免上层过早读回
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN) begin
		fdma_wstart_locked	<=	1'b0;
		fdma_wdata_done		<=	1'b0;
	end
	else if(fdma_wstart) begin
		fdma_wstart_locked	<=	1'b1;
		fdma_wdata_done		<=	1'b0;
	end
	else if(fdma_wend)
		fdma_wdata_done		<=	1'b1;
	else if(fdma_wdata_done && w_outstanding == 0) begin
		fdma_wstart_locked	<=	1'b0;
		fdma_wdata_done		<=	1'b0;
	end
end

//AXI4 write burst lenth busrt addr ------------------------------
//当fdma_wstart信号有效，代表一次新的FDMA传输，首先把本次fdma的地址寄存到axi_awaddr
//作为第一次axi burst的地址(低位对齐全0)。之后每次aw握手完成，自动计算下次axi的burst地址
always@(posedge M_AXI_ACLK) begin
	if(fdma_wstart)
		axi_awaddr	<=	{I_fdma_waddr[M_AXI_ADDR_WIDTH-1:ADDR_LSB], {ADDR_LSB{1'b0}}};
	else if(aw_next)
		axi_awaddr	<=	axi_awaddr + axi_wburst_size;
end

//AXI4 addr valid and write addr-----------------------------------
//outstanding机制：只要FDMA写传输进行中、还有剩余数据、在途事务未达到M_AXI_OUTSTANDING
//上限，且当前无挂起的awvalid，就继续发起下一次写地址请求
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		axi_awvalid	<=	1'b0;
	else if(fdma_wstart_locked && w_outstanding < M_AXI_OUTSTANDING && w_burst_remain != 16'd0 && ~axi_awvalid)
		axi_awvalid	<=	1'b1;
	else if(aw_next)
		axi_awvalid	<=	1'b0;
end

//AXI4 write data---------------------------------------------------
//aw握手成功后开始发送写数据；当前burst最后一拍时，若还有在途credit则保持wvalid
//实现背靠背burst，否则撤销wvalid等待下一次aw握手
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || fdma_wend)
		axi_wvalid	<=	1'b0;
	else if(aw_next)
		axi_wvalid	<=	1'b1;
	else if(axi_wlast && M_AXI_WREADY) begin
		if(w_credit > 1)
			axi_wvalid	<=	1'b1;
		else
			axi_wvalid	<=	1'b0;
	end
end

//AXI4 write data burst len counter----------------------------------
//每次axi写burst的节拍计数器，计满队列中缓存的burst长度到达最后一拍，清零准备下一个burst
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || (axi_wlast && M_AXI_WREADY))
		w_burst_cnt	<=	9'd0;
	else if(w_next)
		w_burst_cnt	<=	w_burst_cnt + 1'b1;
end

//fdma write data burst len counter----------------------------------
//fdma_wleft_cnt用于记录一次FDMA剩余需要传输的数据数量
always@(posedge M_AXI_ACLK) begin
	if(fdma_wstart)
		fdma_wleft_cnt	<=	I_fdma_wsize;
	else if(w_next)
		fdma_wleft_cnt	<=	fdma_wleft_cnt - 1'b1;
end

//记录一次FDMA剩余未发起axi传输的数据数量，每次aw握手完成扣除本次burst长度
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || fdma_wend)
		w_burst_remain	<=	0;
	else if(fdma_wstart)
		w_burst_remain	<=	I_fdma_wsize;
	else if(aw_next)
		w_burst_remain	<=	w_burst_remain - w_burst_len[8:0];
end

//写数据通道credit管理：aw握手成功+1代表预支一个burst的发送权，burst发送完成-1，
//保证W通道发送的数据不会超出AW已发起的范围
always @(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		w_credit	<=	0;
	else begin
		case({aw_next, (axi_wlast && M_AXI_WREADY)})
			2'b10	: w_credit	<=	w_credit + 1'b1;
			2'b01	: w_credit	<=	w_credit - 1'b1;
			default	: w_credit	<=	w_credit;
		endcase
	end
end

//在途写事务计数：aw握手成功+1，收到B响应-1，用于限制outstanding深度
always @(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		w_outstanding	<=	0;
	else begin
		case({aw_next, b_next})
			2'b10	: w_outstanding	<=	w_outstanding + 1'b1;
			2'b01	: w_outstanding	<=	w_outstanding - 1'b1;
			default	: w_outstanding	<=	w_outstanding;
		endcase
	end
end

//outstanding burst长度队列：aw握手成功时把本次burst长度写入队列，
//wlast产生时按先进先出顺序读出，用于产生每个burst的LAST信号
always@(posedge M_AXI_ACLK) begin
	if(aw_next)
		w_mem[w_wptr]	<=	w_burst_len[8:0];
end

//burst长度队列写指针，随aw握手推进，循环回卷
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		w_wptr	<=	{PTR_WIDTH{1'b0}};
	else if(aw_next)
		w_wptr	<=	(w_wptr == M_AXI_OUTSTANDING-1) ? {PTR_WIDTH{1'b0}} : w_wptr + 1'b1;
end

//burst长度队列读指针，随burst完成(wlast)推进，循环回卷
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		w_rptr	<=	{PTR_WIDTH{1'b0}};
	else if(axi_wlast && M_AXI_WREADY)
		w_rptr	<=	(w_rptr == M_AXI_OUTSTANDING-1) ? {PTR_WIDTH{1'b0}} : w_rptr + 1'b1;
end

//fdma axi read----------------------------------------------
reg		[M_AXI_ADDR_WIDTH-1:0]	axi_araddr;		//AXI4读地址
reg								axi_arvalid;	//AXI4读地址有效
reg								axi_rready;		//AXI4读准备好
reg		[8:0]					r_burst_cnt;	//每次axi读burst的节拍计数器
reg								fdma_rstart_locked;	//FDMA读传输进行中，lock住，用于时序控制
reg		[15:0]					fdma_rleft_cnt;	//fdma的读数据计数器，记录一次FDMA剩余需要传输的数据数量

wire							r_next;			//当valid ready信号都有效，代表AXI4读数据传输有效
wire							ar_next;		//AXI4读地址握手成功
wire							axi_rlast;		//AXI4读LAST信号
wire	[15:0]					axi_rburst_size;	//axi读传输的地址长度计算
wire							fdma_rend;		//本次FDMA读传输结束标志
wire							fdma_rstart;	//FDMA读传输启动脉冲，保持1个M_AXI_ACLK时钟周期
//4K boundary：读burst长度约束相关信号
wire	[12:0]					r_4k_remain;	//当前地址距离下一个4K边界的剩余字节数
wire	[12:0]					r_4k_beats;		//4K边界内剩余可传输的beat数
wire	[15:0]					r_burst_lim;	//受剩余数据量和最大burst长度限制的本次传输长度
wire	[15:0]					r_burst_len;	//当前axi读burst长度(剩余量/最大burst/4K边界三者取最小)
reg		[15:0]					r_burst_remain;	//一次FDMA剩余未发起axi传输的数据数量
//outstanding：读在途事务管理相关信号
reg		[PTR_WIDTH:0]			r_outstanding;	//在途读事务数(AR已发出未收到RLAST)

//AXI4 read addr channel -------------------------------------
assign	M_AXI_ARID		=	M_AXI_ID;	//读地址ID，用来标志一组读信号,M_AXI_ID是通过参数接口定义
assign	M_AXI_ARADDR	=	axi_araddr;
assign	M_AXI_ARLEN		=	r_burst_len - 1;	//AXI4 burst的长度
assign	M_AXI_ARSIZE	=	clogb2(AXI_BYTES - 1);
assign	M_AXI_ARBURST	=	2'b01;	//AXI4的burst类型INCR模式，地址递增
assign	M_AXI_ARLOCK	=	1'b0;	//不使用cache,不使用buffer
assign	M_AXI_ARCACHE	=	4'b0010;
assign	M_AXI_ARPROT	=	3'h0;
assign	M_AXI_ARQOS		=	4'h0;
assign	M_AXI_ARVALID	=	axi_arvalid;
//AXI4 read data channel -------------------------------------
assign	M_AXI_RREADY	=	axi_rready & I_fdma_rready;	//读数据准备好，这里必须设置I_fdma_rready有效
//fdma read interface ----------------------------------------
assign	O_fdma_rdata		=	M_AXI_RDATA;
assign	O_fdma_rvalid		=	M_AXI_RVALID && axi_rready;
assign	O_fdma_rbusy		=	fdma_rstart_locked;	//FDMA读忙标志

assign	r_next			=	M_AXI_RVALID & M_AXI_RREADY;
assign	ar_next			=	M_AXI_ARVALID & M_AXI_ARREADY;
assign	axi_rlast		=	r_next && M_AXI_RLAST;
assign	axi_rburst_size	=	r_burst_len * AXI_BYTES;
assign	fdma_rend		=	r_next && (fdma_rleft_cnt == 1);	//当最后一个数据的时候，产生fdma_rend信号代表本次fdma传输结束
//fdma read start control-------------------------------------
assign	fdma_rstart		=	fdma_rstart_locked == 1'b0 && I_fdma_rareq == 1'b1 && I_fdma_rsize != 0;

//4K boundary burst len caculate -----------------------------
//读通道4K边界计算与写通道对称：剩余数据量、最大burst长度、4K边界剩余空间三者取最小
assign	r_4k_remain		=	13'h1000 - {1'b0, axi_araddr[11:0]};
assign	r_4k_beats		=	r_4k_remain >> ADDR_LSB;
assign	r_burst_lim		=	(r_burst_remain < M_AXI_BUSRT_LEN) ? r_burst_remain : M_AXI_BUSRT_LEN;
assign	r_burst_len		=	(r_burst_lim < {3'd0, r_4k_beats}) ? r_burst_lim : {3'd0, r_4k_beats};

//在整个读过程中fdma_rstart_locked将保持有效，直到本次FDMA读结束
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || fdma_rend)
		fdma_rstart_locked	<=	1'b0;
	else if(fdma_rstart)
		fdma_rstart_locked	<=	1'b1;
end

//AXI4 read burst lenth busrt addr ------------------------------
//当fdma_rstart信号有效，代表一次新的FDMA传输，首先把本次fdma的地址寄存到axi_araddr
//作为第一次axi burst的地址(低位对齐全0)。之后每次ar握手完成，自动计算下次axi的burst地址
always@(posedge M_AXI_ACLK) begin
	if(fdma_rstart)
		axi_araddr	<=	{I_fdma_raddr[M_AXI_ADDR_WIDTH-1:ADDR_LSB], {ADDR_LSB{1'b0}}};
	else if(ar_next)
		axi_araddr	<=	axi_araddr + axi_rburst_size;
end

//AXI4 addr valid and read addr-----------------------------------
//outstanding机制：只要FDMA读传输进行中、还有剩余数据、在途事务未达到M_AXI_OUTSTANDING
//上限，且当前无挂起的arvalid，就继续发起下一次读地址请求
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		axi_arvalid	<=	1'b0;
	else if(fdma_rstart_locked && r_outstanding < M_AXI_OUTSTANDING && r_burst_remain != 16'd0 && ~axi_arvalid)
		axi_arvalid	<=	1'b1;
	else if(ar_next)
		axi_arvalid	<=	1'b0;
end

//AXI4 read data---------------------------------------------------
//ar握手成功后准备好接收读数据；当前burst最后一拍时，若还有在途读事务则保持rready
//实现背靠背burst，否则撤销rready等待下一次ar握手
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || fdma_rend)
		axi_rready	<=	1'b0;
	else if(ar_next)
		axi_rready	<=	1'b1;
	else if(axi_rlast) begin
		if(r_outstanding > 1)
			axi_rready	<=	1'b1;
		else
			axi_rready	<=	1'b0;
	end
end

//AXI4 read data burst len counter----------------------------------
//每次axi读burst的节拍计数器
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || axi_rlast)
		r_burst_cnt	<=	9'd0;
	else if(r_next)
		r_burst_cnt	<=	r_burst_cnt + 1'b1;
end

//fdma read data burst len counter----------------------------------
//fdma_rleft_cnt用于记录一次FDMA剩余需要传输的数据数量
always@(posedge M_AXI_ACLK) begin
	if(fdma_rstart)
		fdma_rleft_cnt	<=	I_fdma_rsize;
	else if(r_next)
		fdma_rleft_cnt	<=	fdma_rleft_cnt - 1'b1;
end

//记录一次FDMA剩余未发起axi传输的数据数量，每次ar握手完成扣除本次burst长度
always@(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN || fdma_rend)
		r_burst_remain	<=	0;
	else if(fdma_rstart)
		r_burst_remain	<=	I_fdma_rsize;
	else if(ar_next)
		r_burst_remain	<=	r_burst_remain - r_burst_len[8:0];
end

//在途读事务计数：ar握手成功+1，收到rlast-1，用于限制outstanding深度
always @(posedge M_AXI_ACLK) begin
	if(~M_AXI_ARESETN)
		r_outstanding	<=	0;
	else begin
		case({ar_next, axi_rlast})
			2'b10	: r_outstanding	<=	r_outstanding + 1'b1;
			2'b01	: r_outstanding	<=	r_outstanding - 1'b1;
			default	: r_outstanding	<=	r_outstanding;
		endcase
	end
end


endmodule
