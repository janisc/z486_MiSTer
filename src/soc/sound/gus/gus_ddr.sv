// GUS sample memory in the HPS DDR3: one megabyte of bytes from the 64-bit word address BASE on,
// read and written one beat at a time through a port shared with other masters (since z486 20261228
// that port also carries the CPU's main memory, so its latency varies a lot).
//
// mode 0 (the default): a four-way set-associative cache of 1024 words (eight bytes each) in block RAM,
//   and voice reads hardly ever wait. The GF1 reads one word per voice slot; each voice walks through its
//   samples in order, so its next word is nearly always the one it read last or the one beside it (after
//   it, or before it: a voice can play backwards). Four ways per set: a few voices whose words fall into
//   the same set do not throw each other out (a direct-mapped cache did, on every frame, and every such
//   miss became a sample of silence: heard as static); the set number mixes in higher address bits, so
//   samples that start on aligned addresses spread over the sets.
//   A voice read is answered from the cache; a voice read whose word is not there waits for it, fetched
//   first of all, but at most VWAIT clocks (2 us): then it is answered with silence (0; the samples are
//   signed) and the word arrives for the next time. Every voice read also asks ahead of time for the word it
//   will need next: the next one in the second half of a word, the previous one in the first half. The
//   GF1's clock therefore never stands still for long on voice reads (2 us is well inside what it catches
//   up), so the voices' timing (their ends, loops and volume ramps, and the interrupts the music player
//   waits for) stays exact.
//   Transfers (DMA, the DRAM port's peek and poke) stay exact: a read that misses waits for the DDR3, a
//   write goes to the DDR3 and drops the word from the cache.
// mode 1 (test builds): the same cache, but every miss waits for the DDR3, voice reads too.
// mode 2, 3 (test builds): only the last word read is kept, every other read waits (releases 11 to 21).
// A change of mode or a reset invalidates the cache.
//
// Two parts work side by side: the answer path looks a request up and answers it, or hands it to the
// fill engine, which also works through a small queue of words to fetch ahead.

module gus_ddr #(parameter [28:0] BASE = {4'h3, 8'hE0, 17'd0})   // byte address 3E00_0000h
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

localparam [7:0] VWAIT = 8'd180;                           // longest wait for a voice's word: 2 us at 90 MHz
`ifdef Z486NV_GUS_DIAG
localparam bit   DIAG = 1'b1;                              // the counters exist in test builds only
`else
localparam bit   DIAG = 1'b0;
`endif

// a word (17 bits) -> set (8 bits, bits 7:0 mixed with 15:8) and tag (bits 16:8); set ^ tag[7:0] = bits 7:0
function automatic [7:0] set_of(input [16:0] w); set_of = w[7:0] ^ w[15:8]; endfunction

wire [16:0] widx = mem_addr[19:3];                         // the request's word
wire  [7:0] rset = set_of(widx);
wire  [8:0] rtag = widx[16:8];
wire  [5:0] lane = {mem_addr[2:1], 4'b0000};               // bit offset of the aligned 16-bit word
wire        old_mode = mode[1];                            // release 21: the last word read

// ---------------------------------------------------------------- the cache
// A row per set: {victim[1:0], way 3..0 {valid, tag[8:0]}}, kept twice (the answer path and the fill
// engine read them every cycle); four data arrays, one per way. Only the fill engine writes.
reg [63:0] cd0 [0:255];
reg [63:0] cd1 [0:255];
reg [63:0] cd2 [0:255];
reg [63:0] cd3 [0:255];
reg [41:0] row_a [0:255];
reg [41:0] row_b [0:255];
reg        f_rwe = 0;                                      // write a row (tags, victim)
reg  [3:0] f_dwe = 0;                                      // write a way's data
reg  [7:0] f_wset;
reg [41:0] f_wrow;
reg [63:0] f_wdata;
reg  [7:0] f_rset;                                         // the set the fill engine reads
reg [63:0] d0_q, d1_q, d2_q, d3_q;
reg [41:0] ra_q, rb_q;
reg        wrote_q = 0;                                    // a set was written on the edge the answer path read
reg  [7:0] wrote_set_q;
always @(posedge clk) begin
	if (f_dwe[0]) cd0[f_wset] <= f_wdata;
	if (f_dwe[1]) cd1[f_wset] <= f_wdata;
	if (f_dwe[2]) cd2[f_wset] <= f_wdata;
	if (f_dwe[3]) cd3[f_wset] <= f_wdata;
	if (f_rwe) begin
		row_a[f_wset] <= f_wrow;
		row_b[f_wset] <= f_wrow;
	end
	d0_q        <= cd0[rset];
	d1_q        <= cd1[rset];
	d2_q        <= cd2[rset];
	d3_q        <= cd3[rset];
	ra_q        <= row_a[rset];
	rb_q        <= row_b[f_rset];
	wrote_q     <= f_rwe | (|f_dwe);
	wrote_set_q <= f_wset;
end
// the answer path's look-up
wire [3:0] hw;
genvar g;
generate for (g = 0; g < 4; g = g + 1) begin : g_hit
	assign hw[g] = ra_q[g*10+9] && (ra_q[g*10 +: 9] == rtag);
end endgenerate
wire        chit  = |hw;
wire [63:0] cline = hw[0] ? d0_q : hw[1] ? d1_q : hw[2] ? d2_q : d3_q;
wire        stale = wrote_q && (wrote_set_q == rset);      // read while being written: look again

// the last word read (modes 2, 3)
reg [16:0] tag1;
reg        tag1_valid = 0;
reg [63:0] kept;
wire       hit1 = tag1_valid && (tag1 == widx);

// ---------------------------------------------------------------- words to fetch
reg [16:0] q [0:7];
reg  [2:0] q_wr = 0, q_rd = 0;
reg  [3:0] q_n = 0;
reg        q_push, q_pop;                                  // this cycle's (blocking temporaries)
reg [16:0] q_in;
// the word a voice waits for: fetched before the queue
reg        dem_valid = 0;
reg [16:0] dem_line;
reg        dem_set, dem_take;                              // this cycle's (blocking temporaries)
reg  [7:0] vw_cnt;

// ---------------------------------------------------------------- the two state machines
localparam [1:0] R_IDLE = 2'd0, R_LOOK = 2'd1, R_WAIT = 2'd2, R_VWAIT = 2'd3;
localparam [3:0] F_INIT = 4'd0, F_IDLE = 4'd1, F_TAG = 4'd2, F_CHK = 4'd3, F_GO = 4'd4,
                 F_RD = 4'd5, F_RDW = 4'd6, F_WR = 4'd7, F_WRGO = 4'd8;
reg  [1:0] r_state = R_IDLE;
reg  [3:0] f_state = F_INIT;
reg  [7:0] init_cnt = 0;
reg  [1:0] mode_q = 0;                                     // the mode the cache contents belong to

reg        cpu_req = 0;                                    // the answer path hands a request to the engine
reg        f_cpu = 0;                                      // the engine's transfer answers that request
reg        f_wr = 0;                                       // ... and it is a write
reg [16:0] f_line;                                         // the word the engine works on
reg [41:0] f_row;                                          // its set's row, as read
reg  [1:0] f_way;                                          // the way it goes into (or is dropped from)
reg        f_had;                                          // the word is in the cache already (in f_way)

// the engine's view of the row it read
wire [3:0] fhw;
generate for (g = 0; g < 4; g = g + 1) begin : g_fhit
	assign fhw[g] = rb_q[g*10+9] && (rb_q[g*10 +: 9] == f_line[16:8]);
end endgenerate
wire [1:0] fhw_way = fhw[0] ? 2'd0 : fhw[1] ? 2'd1 : fhw[2] ? 2'd2 : 2'd3;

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
reg [41:0] nrow;                                           // blocking temporary: a row being changed
always @(posedge clk) begin
	mem_ack  <= 1'b0;
	f_rwe    <= 1'b0;
	f_dwe    <= 4'd0;
	q_push    = 1'b0;
	q_pop     = 1'b0;
	q_in      = 17'd0;
	dem_set   = 1'b0;
	dem_take  = 1'b0;
	nrow      = 42'd0;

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
		dem_valid  <= 1'b0;
		mode_q     <= mode;
	end
	else begin
		// ------------------------------------------------ answer path
		case (r_state)
			// not in the cycle after an answer: mem_req is still up then
			R_IDLE:
				if (mem_req & ~mem_ack & (f_state != F_INIT) & (mode == mode_q))
					r_state <= R_LOOK;                     // the set is read on this edge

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
						mem_rdata <= cline[lane +: 16];
						mem_ack   <= 1'b1;
						r_state   <= R_IDLE;
						if (count & ~&diag_hits) diag_hits <= diag_hits + 1'd1;
						if (mem_voice & (mode == 2'd0)) begin  // the word this voice needs next, ahead of time
							q_push = 1'b1;
							q_in   = mem_addr[2] ? widx + 17'd1 : widx - 17'd1;
						end
					end
					else if (~mem_we & mem_voice & (mode == 2'd0)) begin
						dem_set = 1'b1;                     // fetched first, waited for a little
						vw_cnt  <= 8'd0;
						r_state <= R_VWAIT;
					end
					else begin
						cpu_req <= 1'b1;                    // a transfer, or a miss that waits
						r_state <= R_WAIT;
					end
				end

			R_WAIT:
				if (mem_ack) r_state <= R_IDLE;            // the engine answered

			// a voice's word on its way: taken from the fill as it is written, or silence after VWAIT clocks
			R_VWAIT:
				if ((|f_dwe) && (f_wset == rset) && (f_line == widx)) begin
					mem_rdata <= f_wdata[lane +: 16];
					mem_ack   <= 1'b1;
					r_state   <= R_IDLE;
				end
				else if (~stale & chit) begin              // written in the meantime (the set is read every cycle)
					mem_rdata <= cline[lane +: 16];
					mem_ack   <= 1'b1;
					r_state   <= R_IDLE;
				end
				else if (vw_cnt == VWAIT) begin
					mem_rdata <= 16'h0000;
					mem_ack   <= 1'b1;
					r_state   <= R_IDLE;
					if (count & ~&diag_late) diag_late <= diag_late + 1'd1;
				end
				else vw_cnt <= vw_cnt + 1'd1;
			default: r_state <= R_IDLE;
		endcase

		// ------------------------------------------------ fill engine
		case (f_state)
			// all sets empty: after a reset, and when the mode changes
			F_INIT: begin
				f_rwe    <= 1'b1;
				f_wset   <= init_cnt;
				f_wrow   <= 42'd0;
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
					f_wr    <= mem_we;
					a_r     <= mem_addr;
					d_r     <= mem_wdata;
					w_r     <= mem_word;
					f_line  <= widx;
					f_rset  <= rset;
					f_state <= old_mode ? (mem_we ? F_WRGO : F_GO) : F_TAG;
				end
				else if (mode != mode_q) begin
					if (r_state == R_IDLE) begin           // the answer path takes nothing new meanwhile
						init_cnt <= 0;
						f_state  <= F_INIT;
					end
				end
				else if (dem_valid) begin
					dem_take = 1'b1;
					f_cpu   <= 1'b0;
					f_wr    <= 1'b0;
					f_line  <= dem_line;
					f_rset  <= set_of(dem_line);
					f_state <= F_TAG;
				end
				else if (q_n != 4'd0) begin
					q_pop    = 1'b1;
					q_rd    <= q_rd + 1'd1;
					f_cpu   <= 1'b0;
					f_wr    <= 1'b0;
					f_line  <= q[q_rd];
					f_rset  <= set_of(q[q_rd]);
					f_state <= F_TAG;
				end

			F_TAG: f_state <= F_CHK;                       // the row is read on this edge

			F_CHK: begin
				f_row <= rb_q;
				f_had <= |fhw;
				f_way <= (|fhw) ? fhw_way : rb_q[41:40];   // where it is, or the oldest way
				a_r   <= f_cpu ? a_r : {f_line, 3'b000};
				if (f_wr)              f_state <= F_WRGO;  // a write: to the DDR3, then drop the cached copy
				else if (|fhw & ~f_cpu) f_state <= F_IDLE; // a word to fetch ahead that is here already
				else                   f_state <= F_GO;    // a fill (a read that missed refills its own way)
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
						nrow = f_row;
						nrow[f_way*10 +: 10] = {1'b1, f_line[16:8]};
						if (~f_had) nrow[41:40] = f_row[41:40] + 2'd1;   // the next oldest
						f_rwe   <= 1'b1;
						f_dwe   <= 4'b0001 << f_way;
						f_wset  <= f_rset;
						f_wrow  <= nrow;
						f_wdata <= ddr_dout;
					end
					if (f_cpu) begin
						mem_rdata <= ddr_dout[{a_r[2:1], 4'b0000} +: 16];
						mem_ack   <= 1'b1;
						f_cpu     <= 1'b0;
					end
					f_state <= F_IDLE;
				end

			F_WR:
				if (~ddr_busy) begin
					if (old_mode) begin
						if (hit1)
							for (i = 0; i < 8; i = i + 1)
								if (ddr_be[i]) kept[i*8 +: 8] <= ddr_din[i*8 +: 8];
					end
					else if (f_had) begin                  // the word was in the cache: drop it
						nrow = f_row;
						nrow[f_way*10+9] = 1'b0;
						f_rwe  <= 1'b1;
						f_wset <= f_rset;
						f_wrow <= nrow;
					end
					mem_ack <= 1'b1;
					f_cpu   <= 1'b0;
					f_wr    <= 1'b0;
					f_state <= F_IDLE;
				end

			default: f_state <= F_IDLE;
		endcase

		// ------------------------------------------------ the demand and the queue (a full queue drops a word)
		if (dem_set) begin
			dem_valid <= 1'b1;
			dem_line  <= widx;
		end
		else if (dem_take) dem_valid <= 1'b0;
		if (q_push && (q_n != 4'd8)) begin
			q[q_wr] <= q_in;
			q_wr    <= q_wr + 1'd1;
		end
		if (f_state == F_INIT) begin
			q_wr <= 0; q_rd <= 0; q_n <= 0;
			dem_valid <= 1'b0;
		end
		else
			q_n <= q_n + ((q_push && (q_n != 4'd8)) ? 4'd1 : 4'd0) - (q_pop ? 4'd1 : 4'd0);
	end
end

endmodule
