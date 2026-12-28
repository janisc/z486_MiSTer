// GUS sample memory in the HPS DDR3: one megabyte of bytes from the 64-bit word address BASE on,
// read and written one beat at a time through a port shared with other masters.
//
// cache_en = 1: a direct-mapped cache of 2^LINES_LOG2 words (eight bytes each) in block RAM. The GF1
// reads memory in every voice slot, also for voices that stand still, and each voice walks through its
// samples in order, so with the voices taking turns most reads find their word in the cache. One cycle
// of lookup comes before every access; a write goes to the DDR3 and also into a cached copy of its word.
// cache_en = 0: only the last word read is kept (releases 11 to 21). With 14 voices taking turns that
// one word rarely helps, so nearly every read waits for the DDR3, which since z486 20261228 is shared
// with the CPU's main memory. The switch invalidates the cache when it changes.
// Counters for the test tools: reads answered from the cache or the kept word (hits) and reads that went
// to the DDR3 (misses), in either mode.

module gus_ddr #(parameter [28:0] BASE = {4'h3, 8'hE0, 17'd0},   // byte address 3E00_0000h
                 parameter LINES_LOG2 = 8)
(
	input             clk,
	input             reset,
	input             cache_en,

	input             mem_req,
	input             mem_we,
	input             mem_word,
	input      [19:0] mem_addr,
	input      [15:0] mem_wdata,
	output reg [15:0] mem_rdata,
	output reg        mem_ack,

	input             start_ok,       // no other transfer is in flight on the port: one may start
	output            active,         // a request of this master is on the port, or its read data is due
	output     [28:0] ddr_addr,
	output            ddr_rd,
	output            ddr_we,
	output     [63:0] ddr_din,
	output      [7:0] ddr_be,
	input             ddr_busy,       // Avalon waitrequest as this master sees it
	input      [63:0] ddr_dout,
	input             ddr_dout_ready,

	input             diag_clear,
	input             diag_freeze,
	output reg [23:0] diag_hits = 0,
	output reg [23:0] diag_misses = 0
);

localparam [2:0] S_IDLE = 3'd0, S_RD = 3'd1, S_RDW = 3'd2, S_WR = 3'd3, S_LOOK = 3'd4, S_INIT = 3'd5;
localparam       N  = 1 << LINES_LOG2;
localparam       TW = 17 - LINES_LOG2;                     // tag bits
`ifdef Z486NV_GUS_DIAG
localparam bit   DIAG = 1'b1;                              // the counters exist in test builds only
`else
localparam bit   DIAG = 1'b0;
`endif

reg  [2:0] state = S_INIT;

wire [16:0] widx = mem_addr[19:3];
wire  [5:0] lane = {mem_addr[2:1], 4'b0000};               // bit offset of the aligned 16-bit word

// the last word read (cache_en = 0)
reg [16:0] tag;
reg        tag_valid = 0;
reg [63:0] kept;
wire       hit1 = tag_valid && (tag == widx);

// the cache (cache_en = 1): data and {valid, tag} per line, read every cycle at the request's line
reg [63:0] cdata [0:N-1];
reg [TW:0] ctag  [0:N-1];
reg [63:0] line_q;
reg [TW:0] ctag_q;
reg        cwe = 0;
reg [LINES_LOG2-1:0] cw_idx;
reg [63:0] cw_data;
reg [TW:0] cw_tag;
always @(posedge clk) begin
	if (cwe) begin
		cdata[cw_idx] <= cw_data;
		ctag[cw_idx]  <= cw_tag;
	end
	line_q <= cdata[widx[LINES_LOG2-1:0]];
	ctag_q <= ctag[widx[LINES_LOG2-1:0]];
end
wire chit = ctag_q[TW] && (ctag_q[TW-1:0] == widx[16:LINES_LOG2]);

reg [LINES_LOG2-1:0] init_cnt;
reg        cache_q = 0;                                    // the mode the contents belong to
reg        whit;                                           // a write: its word was in the cache
reg [63:0] wline;

// the transfer on the port is driven from registers loaded when it starts (the request itself is
// stable for the whole transfer, so the GF1's address logic stays off the port's paths)
reg [19:0] a_r;
reg [15:0] d_r;
reg        w_r;

assign active   = (state == S_RD) | (state == S_RDW) | (state == S_WR);
assign ddr_addr = BASE | {12'd0, a_r[19:3]};
assign ddr_rd   = (state == S_RD);
assign ddr_we   = (state == S_WR);
assign ddr_be   = w_r ? (8'b0000_0011 << {a_r[2:1], 1'b0}) : (8'b0000_0001 << a_r[2:0]);
assign ddr_din  = w_r ? {4{d_r}} : {8{d_r[7:0]}};

integer i;
always @(posedge clk) begin
	mem_ack <= 1'b0;
	cwe     <= 1'b0;

	if (diag_clear) begin
		diag_hits   <= 0;
		diag_misses <= 0;
	end

	if (reset) begin
		state     <= S_INIT;
		init_cnt  <= 0;
		tag_valid <= 1'b0;
	end
	else case (state)
		// all lines invalid: after a reset, and when the switch changes
		S_INIT: begin
			cwe      <= 1'b1;
			cw_idx   <= init_cnt;
			cw_tag   <= 0;
			init_cnt <= init_cnt + 1'd1;
			if (&init_cnt) begin
				state   <= S_IDLE;
				cache_q <= cache_en;
			end
		end

		S_IDLE:
			if (cache_en != cache_q) begin
				tag_valid <= 1'b0;
				init_cnt  <= 0;
				state     <= S_INIT;
			end
			// not in the cycle after an answer (mem_req is still up then), and not while a line is being
			// written (cwe: the write lands on this edge, a read of the same line would see the old one)
			else if (mem_req & ~mem_ack & ~cwe) begin
				if (cache_q)
					state <= S_LOOK;                       // the line is read on this edge
				else if (~mem_we & hit1) begin
					mem_rdata <= kept[lane +: 16];
					mem_ack   <= 1'b1;
					if (DIAG & ~diag_clear & ~diag_freeze & ~&diag_hits) diag_hits <= diag_hits + 1'd1;
				end
				else if (start_ok) begin
					a_r   <= mem_addr;
					d_r   <= mem_wdata;
					w_r   <= mem_word;
					state <= mem_we ? S_WR : S_RD;
					if (DIAG & ~mem_we & ~diag_clear & ~diag_freeze & ~&diag_misses) diag_misses <= diag_misses + 1'd1;
				end
			end

		S_LOOK:
			if (~mem_we & chit) begin
				mem_rdata <= line_q[lane +: 16];
				mem_ack   <= 1'b1;
				state     <= S_IDLE;
				if (DIAG & ~diag_clear & ~diag_freeze & ~&diag_hits) diag_hits <= diag_hits + 1'd1;
			end
			else if (start_ok) begin
				a_r   <= mem_addr;
				d_r   <= mem_wdata;
				w_r   <= mem_word;
				whit  <= chit;
				wline <= line_q;
				state <= mem_we ? S_WR : S_RD;
				if (DIAG & ~mem_we & ~diag_clear & ~diag_freeze & ~&diag_misses) diag_misses <= diag_misses + 1'd1;
			end

		// Avalon-MM: the request is held until the port accepts it
		S_RD:
			if (~ddr_busy) state <= S_RDW;

		S_RDW:
			if (ddr_dout_ready) begin
				if (cache_q) begin
					cwe     <= 1'b1;
					cw_idx  <= a_r[LINES_LOG2+2:3];
					cw_data <= ddr_dout;
					cw_tag  <= {1'b1, a_r[19:LINES_LOG2+3]};
				end
				else begin
					kept      <= ddr_dout;
					tag       <= widx;
					tag_valid <= 1'b1;
				end
				mem_rdata <= ddr_dout[lane +: 16];
				mem_ack   <= 1'b1;
				state     <= S_IDLE;
			end

		S_WR:
			if (~ddr_busy) begin
				if (cache_q) begin
					if (whit) begin
						cwe    <= 1'b1;
						cw_idx <= a_r[LINES_LOG2+2:3];
						cw_tag <= {1'b1, a_r[19:LINES_LOG2+3]};
						for (i = 0; i < 8; i = i + 1)
							cw_data[i*8 +: 8] <= ddr_be[i] ? ddr_din[i*8 +: 8] : wline[i*8 +: 8];
					end
				end
				else if (hit1) begin
					for (i = 0; i < 8; i = i + 1)
						if (ddr_be[i]) kept[i*8 +: 8] <= ddr_din[i*8 +: 8];
				end
				mem_ack <= 1'b1;
				state   <= S_IDLE;
			end

		default: state <= S_IDLE;
	endcase
end

endmodule
