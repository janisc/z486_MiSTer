// GUS sample memory in the HPS DDR3: one megabyte of bytes from the 64-bit word address BASE on,
// read and written one beat at a time through a port shared with other masters (since z486 20261228
// that port also carries the CPU's main memory, so its latency varies a lot).
//
// mode 0 (the default): a direct-mapped cache of 2^LINES_LOG2 words (eight bytes each) in block RAM,
//   and a voice read never waits for the DDR3. The GF1 reads one word per voice slot; each voice walks
//   through its samples in order, so its next word is nearly always the one it read last or the one
//   after. A voice read is answered at once: from the cache, or, when its word is not there yet, with
//   silence (0; the samples are signed), and the word is fetched in the background. Every voice read in
//   the second half of a word also asks for the next word ahead of time. A miss can then only happen
//   where a voice jumps (a loop, a new sample): one sample of silence, which is not heard.
//   The GF1's clock therefore never stands still for the DDR3 on voice reads, and the voices' timing
//   (their ends, loops and volume ramps, and the interrupts the music player waits for) stays exact.
//   Transfers (DMA, the DRAM port's peek and poke) stay exact too: a read that misses waits for the
//   DDR3, a write goes to the DDR3 and drops the word from the cache.
// mode 1 (test builds): the same cache, but every miss waits for the DDR3, voice reads too.
// mode 2, 3 (test builds): only the last word read is kept, every other read waits (releases 11 to 21).
// A change of mode or a reset invalidates the cache.
//
// Two parts work side by side: the answer path looks a request up and answers it, or hands it to the
// fill engine, which also works through a small queue of words to fetch ahead.

module gus_ddr #(parameter [28:0] BASE = {4'h3, 8'hE0, 17'd0},   // byte address 3E00_0000h
                 parameter LINES_LOG2 = 8)
(
	input             clk,
	input             reset,
	input       [1:0] mode,

	input             mem_req,
	input             mem_voice,      // a voice read: may be answered without its data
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
	output reg [23:0] diag_hits = 0,  // reads answered from the cache (or the last word read)
	output reg [23:0] diag_late = 0,  // voice reads answered with silence (mode 0)
	output reg [23:0] diag_ddr  = 0   // reads from the DDR3 (misses that waited, fills, words fetched ahead)
);

localparam       N  = 1 << LINES_LOG2;
localparam       TW = 17 - LINES_LOG2;                     // tag bits
`ifdef Z486NV_GUS_DIAG
localparam bit   DIAG = 1'b1;                              // the counters exist in test builds only
`else
localparam bit   DIAG = 1'b0;
`endif

wire [16:0] widx = mem_addr[19:3];                         // the request's word
wire  [5:0] lane = {mem_addr[2:1], 4'b0000};               // bit offset of the aligned 16-bit word
wire        old_mode = mode[1];                            // release 21: the last word read

// ---------------------------------------------------------------- the cache
// data and {valid, tag} per line; the tags twice, so the answer path and the fill engine can each read
// them every cycle. Only the fill engine writes.
reg [63:0] cdata  [0:N-1];
reg [TW:0] ctag_a [0:N-1];
reg [TW:0] ctag_b [0:N-1];
reg        f_we = 0;
reg [LINES_LOG2-1:0] f_widx;
reg [63:0] f_wdata;
reg [TW:0] f_wtag;
reg [LINES_LOG2-1:0] f_ridx;
reg [63:0] line_q;
reg [TW:0] tag_a_q, tag_b_q;
reg        wrote_q = 0;                                    // a line was written on the edge the answer path read
reg [LINES_LOG2-1:0] wrote_idx_q;
always @(posedge clk) begin
	if (f_we) begin
		cdata[f_widx]  <= f_wdata;
		ctag_a[f_widx] <= f_wtag;
		ctag_b[f_widx] <= f_wtag;
	end
	line_q      <= cdata[widx[LINES_LOG2-1:0]];
	tag_a_q     <= ctag_a[widx[LINES_LOG2-1:0]];
	tag_b_q     <= ctag_b[f_ridx];
	wrote_q     <= f_we;
	wrote_idx_q <= f_widx;
end
wire chit  = tag_a_q[TW] && (tag_a_q[TW-1:0] == widx[16:LINES_LOG2]);
wire stale = wrote_q && (wrote_idx_q == widx[LINES_LOG2-1:0]);   // read while being written: look again

// the last word read (modes 2, 3)
reg [16:0] tag1;
reg        tag1_valid = 0;
reg [63:0] kept;
wire       hit1 = tag1_valid && (tag1 == widx);

// ---------------------------------------------------------------- words to fetch: {and the next one, word}
reg [17:0] q [0:3];
reg  [1:0] q_wr = 0, q_rd = 0;
reg  [2:0] q_n = 0;
reg        q_push, q_pop;                                  // this cycle's (blocking temporaries)
reg [17:0] q_in;

// ---------------------------------------------------------------- the two state machines
localparam [1:0] R_IDLE = 2'd0, R_LOOK = 2'd1, R_WAIT = 2'd2;
localparam [3:0] F_INIT = 4'd0, F_IDLE = 4'd1, F_TAG = 4'd2, F_CHK = 4'd3, F_GO = 4'd4,
                 F_RD = 4'd5, F_RDW = 4'd6, F_WR = 4'd7, F_WRGO = 4'd8;
reg  [1:0] r_state = R_IDLE;
reg  [3:0] f_state = F_INIT;
reg [LINES_LOG2-1:0] init_cnt = 0;
reg  [1:0] mode_q = 0;                                     // the mode the cache contents belong to

reg        cpu_req = 0;                                    // the answer path hands a request to the engine
reg        f_cpu = 0;                                      // the engine's transfer answers that request
reg [16:0] f_line;                                         // the word the engine fetches
reg        f_pair;                                         // ... and then the one after it

// the transfer on the port is driven from registers loaded when it starts
reg [19:0] a_r;
reg [15:0] d_r;
reg        w_r;

assign active   = (f_state == F_RD) | (f_state == F_RDW) | (f_state == F_WR);
assign ddr_addr = BASE | {12'd0, a_r[19:3]};
assign ddr_rd   = (f_state == F_RD);
assign ddr_we   = (f_state == F_WR);
assign ddr_be   = w_r ? (8'b0000_0011 << {a_r[2:1], 1'b0}) : (8'b0000_0001 << a_r[2:0]);
assign ddr_din  = w_r ? {4{d_r}} : {8{d_r[7:0]}};

wire count = DIAG & ~diag_clear & ~diag_freeze;
integer i;
always @(posedge clk) begin
	mem_ack <= 1'b0;
	f_we    <= 1'b0;
	q_push   = 1'b0;
	q_pop    = 1'b0;
	q_in     = 18'd0;

	if (diag_clear) begin
		diag_hits <= 0;
		diag_late <= 0;
		diag_ddr  <= 0;
	end

	if (reset) begin
		r_state    <= R_IDLE;
		f_state    <= F_INIT;
		init_cnt   <= 0;
		cpu_req    <= 1'b0;
		tag1_valid <= 1'b0;
		q_wr <= 0; q_rd <= 0; q_n <= 0;
		mode_q     <= mode;
	end
	else begin
		// ------------------------------------------------ answer path
		case (r_state)
			// not in the cycle after an answer: mem_req is still up then
			R_IDLE:
				if (mem_req & ~mem_ack & (f_state != F_INIT) & (mode == mode_q))
					r_state <= R_LOOK;                     // the line is read on this edge

			R_LOOK:
				if (old_mode) begin
					if (~mem_we & hit1) begin
						mem_rdata <= kept[lane +: 16];
						mem_ack   <= 1'b1;
						r_state   <= R_IDLE;
						if (count & ~&diag_hits) diag_hits <= diag_hits + 1'd1;
					end
					else begin
						cpu_req <= 1'b1;
						r_state <= R_WAIT;
					end
				end
				else if (~stale) begin
					if (~mem_we & chit) begin
						mem_rdata <= line_q[lane +: 16];
						mem_ack   <= 1'b1;
						r_state   <= R_IDLE;
						if (count & ~&diag_hits) diag_hits <= diag_hits + 1'd1;
						if (mem_voice & mem_addr[2] & (mode == 2'd0)) begin
							q_push = 1'b1;
							q_in   = {1'b0, widx + 17'd1};    // the next word, ahead of time
						end
					end
					else if (~mem_we & mem_voice & (mode == 2'd0)) begin
						mem_rdata <= 16'h0000;              // silence now, the word in the background
						mem_ack   <= 1'b1;
						r_state   <= R_IDLE;
						q_push     = 1'b1;
						q_in       = {1'b1, widx};          // this word and the next
						if (count & ~&diag_late) diag_late <= diag_late + 1'd1;
					end
					else begin
						cpu_req <= 1'b1;                    // a transfer, or a miss that waits
						r_state <= R_WAIT;
					end
				end

			R_WAIT:
				if (mem_ack) r_state <= R_IDLE;            // the engine answered
			default: r_state <= R_IDLE;
		endcase

		// ------------------------------------------------ fill engine
		case (f_state)
			// all lines invalid: after a reset, and when the mode changes
			F_INIT: begin
				f_we     <= 1'b1;
				f_widx   <= init_cnt;
				f_wtag   <= 0;
				f_wdata  <= 64'd0;
				init_cnt <= init_cnt + 1'd1;
				if (&init_cnt) begin
					f_state    <= F_IDLE;
					mode_q     <= mode;
					tag1_valid <= 1'b0;
				end
			end

			// a request handed over comes first (the answer path waits for it, also across a change of mode)
			F_IDLE:
				if (cpu_req) begin
					cpu_req <= 1'b0;
					f_cpu   <= 1'b1;
					a_r     <= mem_addr;
					d_r     <= mem_wdata;
					w_r     <= mem_word;
					f_line  <= widx;
					f_pair  <= 1'b0;
					f_state <= mem_we ? F_WRGO : F_GO;
				end
				else if (mode != mode_q) begin
					if (r_state == R_IDLE) begin           // the answer path takes nothing new meanwhile
						init_cnt <= 0;
						f_state  <= F_INIT;
					end
				end
				else if (q_n != 3'd0) begin
					q_pop    = 1'b1;
					{f_pair, f_line} <= q[q_rd];
					f_ridx  <= q[q_rd][LINES_LOG2-1:0];
					q_rd    <= q_rd + 1'd1;
					f_cpu   <= 1'b0;
					f_state <= F_TAG;
				end

			F_TAG: f_state <= F_CHK;                       // the tag is read on this edge

			F_CHK:
				if (tag_b_q[TW] && (tag_b_q[TW-1:0] == f_line[16:LINES_LOG2])) begin
					if (f_pair) begin                      // here already: the next one
						f_pair  <= 1'b0;
						f_line  <= f_line + 17'd1;
						f_ridx  <= f_line[LINES_LOG2-1:0] + 1'd1;
						f_state <= F_TAG;
					end
					else f_state <= F_IDLE;
				end
				else begin
					a_r     <= {f_line, 3'b000};
					f_state <= F_GO;
				end

			F_GO:   if (start_ok) f_state <= F_RD;
			F_WRGO: if (start_ok) f_state <= F_WR;

			// Avalon-MM: the request is held until the port accepts it
			F_RD: if (~ddr_busy) f_state <= F_RDW;

			F_RDW:
				if (ddr_dout_ready) begin
					if (count & ~&diag_ddr) diag_ddr <= diag_ddr + 1'd1;
					if (old_mode) begin
						kept       <= ddr_dout;
						tag1       <= a_r[19:3];
						tag1_valid <= 1'b1;
					end
					else begin
						f_we    <= 1'b1;
						f_widx  <= a_r[LINES_LOG2+2:3];
						f_wdata <= ddr_dout;
						f_wtag  <= {1'b1, a_r[19:LINES_LOG2+3]};
					end
					if (f_cpu) begin
						mem_rdata <= ddr_dout[{a_r[2:1], 4'b0000} +: 16];
						mem_ack   <= 1'b1;
						f_cpu     <= 1'b0;
						f_state   <= F_IDLE;
					end
					else if (f_pair) begin
						f_pair  <= 1'b0;
						f_line  <= f_line + 17'd1;
						f_ridx  <= f_line[LINES_LOG2-1:0] + 1'd1;
						f_state <= F_TAG;
					end
					else f_state <= F_IDLE;
				end

			F_WR:
				if (~ddr_busy) begin
					if (old_mode) begin
						if (hit1)
							for (i = 0; i < 8; i = i + 1)
								if (ddr_be[i]) kept[i*8 +: 8] <= ddr_din[i*8 +: 8];
					end
					else begin                             // the word may be in the cache: drop it
						f_we    <= 1'b1;
						f_widx  <= a_r[LINES_LOG2+2:3];
						f_wdata <= 64'd0;
						f_wtag  <= 0;
					end
					mem_ack <= 1'b1;
					f_cpu   <= 1'b0;
					f_state <= F_IDLE;
				end

			default: f_state <= F_IDLE;
		endcase

		// ------------------------------------------------ the queue (a word to fetch is dropped when it is full)
		if (q_push && (q_n != 3'd4)) begin
			q[q_wr] <= q_in;
			q_wr    <= q_wr + 1'd1;
		end
		if (f_state == F_INIT) begin
			q_wr <= 0; q_rd <= 0; q_n <= 0;
		end
		else
			q_n <= q_n + ((q_push && (q_n != 3'd4)) ? 3'd1 : 3'd0) - (q_pop ? 3'd1 : 3'd0);
	end
end

endmodule
