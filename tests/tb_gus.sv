// Testbench for the GUS wrapper with its sample memory in the SDRAM module, as the core has it since
// release 22: gus.sv around xolod79's gf1.v on the SoC clock, the clock bridge of system.sv, and
// gus_sdram.sv with ao486's controller (gus_sdram_ctrl.sv) on the system clock at twice the rate,
// against a model of an MT48LC16M16 with board delays. The DRAM poke and peek registers, DMA
// uploads and quick accesses with voices playing must all read back right, the bytes must sit where
// the chip's address says, the SDRAM must be refreshed in time, and the chip clock must keep its
// nominal rate.
//
//   python3 gus_sim_prep.py ../src/soc/sound/gus/gf1.v /tmp/gf1_sim.v
//   python3 gus_sdram_sim_prep.py ../src/soc/sound/gus/gus_sdram_ctrl.sv /tmp/gus_sdram_ctrl_sim.sv
//   iverilog -g2012 -o /tmp/gus.vvp tb_gus.sv ../src/soc/sound/gus/gus.sv ../src/soc/sound/gus/gus_sdram.sv \
//       /tmp/gus_sdram_ctrl_sim.sv /tmp/gf1_sim.v
//   vvp /tmp/gus.vvp
// CLK_RATE is the GUS clock (45 MHz on the core); the SDRAM runs at twice that (-P tb_gus.CLK_RATE=...).
`timescale 1ns/1ps

// behavioural stand-in for Intel's altddio_out (the SDRAM clock output of gus_sdram_ctrl.sv): datain_h
// after the rising edge of outclock, datain_l after the falling one
module altddio_out #(
	parameter extend_oe_disable = "OFF", parameter intended_device_family = "Cyclone V",
	parameter invert_output = "OFF", parameter lpm_hint = "UNUSED", parameter lpm_type = "altddio_out",
	parameter oe_reg = "UNREGISTERED", parameter power_up_high = "OFF", parameter width = 1
)(
	input  [width-1:0] datain_h, input [width-1:0] datain_l, input outclock,
	output [width-1:0] dataout,
	input aclr, input aset, input oe, input outclocken, input sclr, input sset
);
	assign dataout = outclock ? datain_h : datain_l;
endmodule

// MT48LC16M16A2 as gus_sdram_ctrl.sv drives it (single accesses with auto-precharge, CAS latency 2,
// burst length 1), behind the board: the chip sees the clock TCLK ns late, drives read data TAC ns
// after the clock edge before the one where it is due and holds it TOH ns after that edge, and the
// data reaches the FPGA TDQ ns later. Only the GUS's megabyte is stored (bank 0, columns 0-63);
// anything else, and any command out of order, is counted as a protocol error.
module sdram_model #(parameter real TCLK = 3.0, TAC = 5.4, TOH = 2.7, TDQ = 2.0)
(
	input        clk, input cke, input [12:0] a, input [1:0] ba, inout [15:0] dq,
	input        dqml, input dqmh, input ncs, input ncas, input nras, input nwe
);
	reg  [15:0] mem [0:524287];
	reg  [12:0] row [0:3];
	reg   [3:0] open = 0;
	reg  [11:0] mode = 12'hFFF;
	integer     errors = 0, refreshes = 0, reads = 0, writes = 0;
	real        last_ref = 0, ref_gap_max = 0;
	wire        sclk;
	assign #(TCLK) sclk = clk;
	reg  [15:0] dq_out = 0;
	reg         dq_oe = 0;
	wire [15:0] dq_out_d;
	wire        dq_oe_d;
	assign #(TDQ) dq_out_d = dq_out;
	assign #(TDQ) dq_oe_d  = dq_oe;
	assign dq = dq_oe_d ? dq_out_d : 16'hzzzz;
	integer k;
	initial for (k = 0; k < 524288; k = k + 1) mem[k] = k[15:0] ^ 16'hA5C3;
	wire [2:0] cmd = {nras, ncas, nwe};
	reg  [18:0] idx;
	task bad(input [8*48-1:0] what); begin errors = errors + 1; if (errors <= 5) $display("  SDRAM model: %0s at %0t", what, $time); end endtask
	always @(posedge sclk) if (cke && !ncs) begin
		case (cmd)
			3'b011: begin                                              // ACTIVE
				if (open[ba]) bad("ACTIVE to an open bank");
				open[ba] <= 1'b1; row[ba] <= a;
			end
			3'b101, 3'b100: begin                                      // READ, WRITE (A10 = auto-precharge)
				if (!open[ba]) bad("READ/WRITE to a closed bank");
				if (ba != 0 || a[8:6] != 0) bad("access outside the GUS's megabyte");
				if (!a[10]) bad("no auto-precharge");
				if (mode[6:4] != 3'd2 || mode[2:0] != 3'd0) bad("mode register not CL2 / BL1");
				open[ba] <= 1'b0;
				idx = {a[5:0], row[ba]};
				if (cmd == 3'b100) begin
					writes = writes + 1;
					if (!dqml) mem[idx][7:0]  <= dq[7:0];
					if (!dqmh) mem[idx][15:8] <= dq[15:8];
				end
				else begin
					reads = reads + 1;
					fork : rd
						reg [15:0] d;
						d = mem[idx];
						begin
							@(posedge sclk); #(TAC) begin dq_out = d; dq_oe = 1'b1; end
							@(posedge sclk); #(TOH) dq_oe = 1'b0;
						end
					join_none
				end
			end
			3'b010: open <= a[10] ? 4'd0 : (open & ~(4'd1 << ba));   // PRECHARGE
			3'b001: begin                                              // AUTO REFRESH
				if (|open) bad("REFRESH with a bank open");
				refreshes = refreshes + 1;
				if (last_ref > 0 && $realtime - last_ref > ref_gap_max) ref_gap_max = $realtime - last_ref;
				last_ref = $realtime;
			end
			3'b000: mode <= a[11:0];                                   // LOAD MODE
			default: ;
		endcase
	end
endmodule

// behavioural stand-in for the altsyncram of gus_spram.v: registered address, unregistered
// output, new data on a read during a write
module spram #(parameter addr_width = 8, parameter data_width = 8)
(
	input                   clock,
	input  [addr_width-1:0] address,
	input  [data_width-1:0] data,
	input                   wren,
	output [data_width-1:0] q
);
	reg [data_width-1:0] mem [0:(1<<addr_width)-1];
	reg [addr_width-1:0] a_r = 0;
	integer k;
	initial for (k = 0; k < (1<<addr_width); k = k + 1) mem[k] = 0;
	always @(posedge clock) begin
		if (wren) mem[address] <= data;
		a_r <= address;
	end
	assign q = mem[a_r];
endmodule

module tb_gus #(
	parameter CLK_RATE = 45_000_000   // the GUS on clk_soc; the SDRAM on clk_sys at twice the rate
);
localparam real CLK_PERIOD = 1000000000.0 / CLK_RATE;   // ns

reg clk = 0;                          // clk_soc
reg clk_sys = 0;
// clk_sys at exactly twice the rate of clk, its edges on clk's, as the PLL makes them: two generators
// with rounded half-periods drift apart (2 ps a GUS clock at 45 MHz), and the clock bridge, built for
// locked edges, then loses its acknowledges after a few hundred microseconds
localparam real SYS_HALF = $rtoi(CLK_PERIOD * 250.0 + 0.5) / 1000.0;   // ns, in whole picoseconds
always #(SYS_HALF) clk_sys = ~clk_sys;
always @(posedge clk_sys) clk = ~clk;

reg reset = 1;
reg enable = 0;

// ---------------------------------------------------------------- I/O bus as iobus_adapter drives it
reg  [15:0] io_address = 0;
reg   [7:0] io_writedata = 0;
reg         io_read = 0, io_write = 0;
reg         gus_cs = 0, fm_cs = 0;
wire  [7:0] readdata;
wire        io_wait;

reg         req_rd = 0, req_wr = 0;
reg  [15:0] req_port = 0;
reg   [7:0] req_data = 0;
reg         done = 0;
reg   [7:0] cap = 0;
reg   [7:0] early = 0;       // the data in the first clock without wait (where ao486's bus captures)
reg   [2:0] st = 0;
integer     wait_cycles = 0, wait_max = 0;
integer     io_gap = 0;      // idle clocks after each I/O operation (the CPU's own time between two of them)

always @(posedge clk) begin
	io_read  <= 0;
	io_write <= 0;
	done     <= 0;
	case (st)
		0: if (req_rd | req_wr) begin                 // address load, selects registered with it
			io_address <= req_port;
			gus_cs <= (req_port[15:4] == 12'h024) || (req_port[15:4] == 12'h034);
			fm_cs  <= (req_port[15:2] == 14'h00E2);
			wait_cycles <= 0;
			st <= 1;
		end
		1: begin                                      // ISSUE
			if (req_rd) io_read <= 1;
			else begin io_write <= 1; io_writedata <= req_data; end
			st <= 2;
		end
		2: if (!io_wait) begin early <= readdata; st <= req_rd ? 3'd3 : 3'd4; end  // WAIT, held by the peripheral
		   else begin
			wait_cycles <= wait_cycles + 1;
			if (wait_cycles > 200000) begin $display("FAIL: io_wait stuck"); $finish; end
		end
		3: begin cap <= readdata; st <= 4; end        // CAP
		4: begin
			done <= 1; st <= 5;
			if (wait_cycles > wait_max) wait_max <= wait_cycles;
		end
		5: st <= 0;
	endcase
end

task io_wr(input [15:0] port, input [7:0] d);
begin
	@(posedge clk); req_port <= port; req_data <= d; req_wr <= 1;
	@(posedge done);
	@(posedge clk); req_wr <= 0;
	@(posedge clk);
	repeat (io_gap) @(posedge clk);
end
endtask

task io_rd(input [15:0] port, output [7:0] d);
begin
	@(posedge clk); req_port <= port; req_rd <= 1;
	@(posedge done);
	d = cap;
	@(posedge clk); req_rd <= 0;
	@(posedge clk);
	repeat (io_gap) @(posedge clk);
end
endtask

// ---------------------------------------------------------------- DMA controller as z486's engine serves a device
// (one word per request: memory read, then ack for one clock with the data, terminal count one
// clock after the ack of the last word, and the channel masks itself)
reg         dack = 0, dtc = 0;
reg  [15:0] dma_rd = 0;
reg   [2:0] dst = 0;
integer     dma_left = 0, dma_idx = 0, dma_lat = 0, dma_words_done = 0;
reg  [15:0] dma_pattern [0:255];
wire        dma_req;

always @(posedge clk) begin
	dack <= 0;
	dtc  <= 0;
	case (dst)
		0: if (dma_req && dma_left > 0) begin dst <= 1; dma_lat <= 2 + ($urandom % 6); end
		1: if (dma_lat == 0) begin dma_rd <= dma_pattern[dma_idx]; dack <= 1; dst <= 4; end
		   else dma_lat <= dma_lat - 1;
		4: begin
			if (dma_left == 1) dtc <= 1;
			dma_left <= dma_left - 1;
			dma_idx  <= dma_idx + 1;
			dma_words_done <= dma_words_done + 1;
			dst <= 5;
		end
		5: dst <= 0;
	endcase
end

// ---------------------------------------------------------------- GUS
wire        mem_req, mem_we, mem_word, mem_ack;
wire [19:0] mem_addr;
wire [15:0] mem_wdata, mem_rdata;
wire [15:0] audio_l, audio_r;
wire        irq;

gus #(.CLK_RATE(CLK_RATE)) dut
(
	.clk(clk), .reset(reset), .enable(enable),
	.io_address8(io_address[8]), .io_address(io_address[3:0]),
	.writedata(io_writedata), .readdata(readdata),
	.gus_cs(gus_cs), .fm_cs(fm_cs), .write(io_write), .read(io_read), .io_wait(io_wait),
	.dma_req(dma_req), .dma_ack(dack), .dma_tc(dtc), .dma_readdata(dma_rd), .dma_writedata(),
	.irq(irq), .audio_l(audio_l), .audio_r(audio_r),
	.mem_req(mem_req), .mem_we(mem_we), .mem_word(mem_word), .mem_addr(mem_addr),
	.mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ack(mem_ack)
);

// the clock bridge of system.sv (g_gus): soc_ph is 1 during the clk_sys cycle that ends at a clk_soc edge
reg  soc_tg = 0, soc_tg_cpu = 0;
always @(posedge clk) soc_tg <= ~soc_tg;
always @(posedge clk_sys) soc_tg_cpu <= soc_tg;
wire soc_ph = (soc_tg == soc_tg_cpu);
reg         req_sys = 0, ack_hold = 0;
reg  [15:0] rdata_hold = 0;
wire        sd_ack;
wire [15:0] sd_rdata;
always @(posedge clk_sys) begin
	if (reset) begin
		req_sys  <= 0;
		ack_hold <= 0;
	end else begin
		if (soc_ph) ack_hold <= 0;
		if (soc_ph && mem_req && !req_sys && !ack_hold) req_sys <= 1;
		if (sd_ack) begin
			req_sys    <= 0;
			ack_hold   <= 1;
			rdata_hold <= sd_rdata;
		end
	end
end
assign mem_ack   = ack_hold;
assign mem_rdata = rdata_hold;

wire        SDRAM_CLK, SDRAM_CKE, SDRAM_DQML, SDRAM_DQMH, SDRAM_nCS, SDRAM_nCAS, SDRAM_nRAS, SDRAM_nWE;
wire [12:0] SDRAM_A;
wire  [1:0] SDRAM_BA;
wire [15:0] SDRAM_DQ;
reg         sd_init = 1;
gus_sdram #(.CYCLES_PER_REFRESH(2 * CLK_RATE / 270_000)) mem
(
	.clk(clk_sys), .init(sd_init),
	.mem_req(req_sys), .mem_we(mem_we), .mem_word(mem_word), .mem_addr(mem_addr),
	.mem_wdata(mem_wdata), .mem_rdata(sd_rdata), .mem_ack(sd_ack),
	.SDRAM_CLK(SDRAM_CLK), .SDRAM_CKE(SDRAM_CKE), .SDRAM_A(SDRAM_A), .SDRAM_BA(SDRAM_BA), .SDRAM_DQ(SDRAM_DQ),
	.SDRAM_DQML(SDRAM_DQML), .SDRAM_DQMH(SDRAM_DQMH), .SDRAM_nCS(SDRAM_nCS), .SDRAM_nCAS(SDRAM_nCAS),
	.SDRAM_nRAS(SDRAM_nRAS), .SDRAM_nWE(SDRAM_nWE)
);
sdram_model chip
(
	.clk(SDRAM_CLK), .cke(SDRAM_CKE), .a(SDRAM_A), .ba(SDRAM_BA), .dq(SDRAM_DQ), .dqml(SDRAM_DQML),
	.dqmh(SDRAM_DQMH), .ncs(SDRAM_nCS), .ncas(SDRAM_nCAS), .nras(SDRAM_nRAS), .nwe(SDRAM_nWE)
);

// the longest wait of the chip clock for the memory, in GUS clocks
integer    req_count = 0, wait_cur = 0, mem_wait_max = 0;
reg mem_req_d = 0;
always @(posedge clk) begin
	mem_req_d <= mem_req;
	if (mem_req & ~mem_req_d) req_count <= req_count + 1;
	if (mem_req) begin
		wait_cur <= wait_cur + 1;
		if (wait_cur + 1 > mem_wait_max) mem_wait_max <= wait_cur + 1;
	end
	else wait_cur <= 0;
end

// ---------------------------------------------------------------- chip clock rate
integer   transitions = 0;
reg       clk2_d = 0;
always @(posedge clk) begin
	clk2_d <= dut.gf1_clk2;
	if (clk2_d != dut.gf1_clk2) transitions <= transitions + 1;
end

// ---------------------------------------------------------------- GUS register access
task gus_reg8(input [7:0] r, input [7:0] v);
begin
	io_wr(16'h343, r);
	io_wr(16'h345, v);
end
endtask

task gus_addr(input [19:0] a);
begin
	io_wr(16'h343, 8'h43);
	io_wr(16'h344, a[7:0]);
	io_wr(16'h345, a[15:8]);
	io_wr(16'h343, 8'h44);
	io_wr(16'h345, {4'h0, a[19:16]});
end
endtask

task poke(input [19:0] a, input [7:0] v);
begin
	gus_addr(a);
	io_wr(16'h347, v);
end
endtask

task peek(input [19:0] a, output [7:0] v);
begin
	gus_addr(a);
	io_rd(16'h347, v);
end
endtask

integer    errors = 0;
integer    n;
integer    guard;
reg  [7:0] st41, st246;

// GF1 DMA upload as the Gravis SDK does it on a 16-bit channel with 8-bit samples: reg 42h =
// DMA address, reg 41h = control (enable, 16-bit channel, terminal count interrupt)
task dma_upload(input [15:0] reg42, input integer words, input [7:0] salt);
	reg [19:0] lin;
begin
	for (n = 0; n < words; n = n + 1) dma_pattern[n] = {8'(2*n+1) ^ salt, 8'(2*n) ^ salt};
	dma_idx = 0; dma_words_done = 0;
	io_wr(16'h240, 8'h08);                 // mix control: enable the IRQ/DMA latches
	io_wr(16'h343, 8'h42);
	io_wr(16'h344, reg42[7:0]);
	io_wr(16'h345, reg42[15:8]);
	dma_left = words;
	io_wr(16'h343, 8'h41);
	io_wr(16'h345, 8'h25);                 // enable | 16-bit channel | TC interrupt
	guard = 0;
	while (!irq && guard < 400000) begin @(posedge clk); guard = guard + 1; end
	if (!irq) begin
		errors = errors + 1;
		$display("  DMA upload of %0d words: NO INTERRUPT after %0d clocks; words taken %0d, drq %b",
		         words, guard, dma_words_done, dma_req);
	end
	else begin
		repeat (400) @(posedge clk);       // the last word is written after the terminal count
		io_rd(16'h246, st246);
		io_wr(16'h343, 8'h41);
		io_rd(16'h345, st41);
		$display("  DMA upload of %0d words: interrupt after %0d clocks, words %0d, status 246h=%02h reg41h=%02h",
		         words, guard, dma_words_done, st246, st41);
		if (!st246[7] || !st41[6]) begin errors = errors + 1; $display("  status bits wrong"); end
	end
	io_wr(16'h343, 8'h41);
	io_wr(16'h345, 8'h00);                 // DMA off
	// the bytes, read back through the peek register: word address a covers linear bytes
	// {a[19:18], a[16:0], 0} and the next
	lin = {reg42[15:14], reg42[12:0], 4'h0, 1'b0};
	for (n = 0; n < 2*words; n = n + 1) begin
		peek(lin + n, v);
		if (v !== (8'(n) ^ salt)) begin
			errors = errors + 1;
			if (errors < 40) $display("    byte %0d at %05h: read %02h, expected %02h", n, lin + n, v, 8'(n) ^ salt);
		end
	end
end
endtask
reg  [7:0] v;
reg [19:0] ta [0:11];
reg [19:0] pa;
reg  [7:0] tv [0:11];
integer    t0_tr;
real       t0, t1, rate;

task run_pass(input [7:0] salt);
begin
	for (n = 0; n < 12; n = n + 1) poke(ta[n], tv[n] ^ salt);
	for (n = 0; n < 12; n = n + 1) begin
		peek(ta[n], v);
		if (v !== (tv[n] ^ salt)) begin
			errors = errors + 1;
			$display("  MISMATCH at %05h: read %02h, expected %02h", ta[n], v, tv[n] ^ salt);
		end
	end
	// the bytes must sit where the chip's address says, in the 16-bit words of the SDRAM (low byte =
	// even address). The GF1 presents an 8-bit access as {a[19:18], a[16:8], a[17], a[7:0]} (its DRAM
	// row/column wiring); the controller's word address is that address's bits 19:1.
	for (n = 0; n < 12; n = n + 1) begin
		pa = {ta[n][19:18], ta[n][16:8], ta[n][17], ta[n][7:0]};
		if (chip.mem[pa[19:1]][pa[0]*8 +: 8] !== (tv[n] ^ salt)) begin
			errors = errors + 1;
			$display("  WRONG PLACE for %05h (chip address %05h): memory holds %02h", ta[n], pa, chip.mem[pa[19:1]][pa[0]*8 +: 8]);
		end
	end
	$display("pass %02h: %0d errors so far, longest I/O wait %0d clocks", salt, errors, wait_max);
end
endtask

// ---------------------------------------------------------------- accesses in quick succession
// What a tight upload or read-back loop does (address register, then the DRAM port), with voices
// playing from different places (every voice slot is a memory read). No access may be answered by
// the leftovers of the one before (the controller keeps the word read last).
task gus_reg16(input [7:0] r, input [15:0] d);
begin
	io_wr(16'h343, r);
	io_wr(16'h344, d[7:0]);
	io_wr(16'h345, d[15:8]);
end
endtask

task voice_addr(input [7:0] r, input [19:0] a);     // "high" register r, "low" register r + 1
begin
	gus_reg16(r, {3'b000, a[19:7]});
	gus_reg16(r + 8'd1, {a[6:0], 9'd0});
end
endtask

integer    vv, pp, bad_peek, bad_pair, bad_poke;
function [7:0] pat(input integer a, input [7:0] salt);
	pat = (a[7:0] ^ a[15:8]) + 8'h33 + salt;
endfunction

task start_voices(input integer count);
begin
	gus_reg8(8'h0E, 8'hCD);                     // 14 voices
	gus_reg8(8'h4C, 8'h03);                     // run, DAC on
	for (vv = 0; vv < count; vv = vv + 1) begin
		io_wr(16'h342, vv[7:0]);
		gus_reg8(8'h00, 8'h03);
		gus_reg8(8'h0D, 8'h03);
		gus_reg16(8'h01, 16'h0400 + vv * 16'h0040);
		voice_addr(8'h02, 20'h60000 + vv * 20'h01000);
		voice_addr(8'h0A, 20'h60000 + vv * 20'h01000);
		voice_addr(8'h04, 20'h60FFF + vv * 20'h01000);
		gus_reg16(8'h09, 16'h0000);
		gus_reg8(8'h0C, 8'h07);
		gus_reg8(8'h00, 8'h08);                 // running, looping
	end
end
endtask

task stop_voices;
begin
	for (vv = 0; vv < 14; vv = vv + 1) begin
		io_wr(16'h342, vv[7:0]);
		gus_reg8(8'h00, 8'h03);
	end
end
endtask

task quick_access(input integer voices, input integer gap, input [7:0] salt);
begin
	io_gap = gap;
	bad_peek = 0; bad_pair = 0; bad_poke = 0;
	for (n = 0; n < 512; n = n + 1) poke(20'h40000 + n, pat(n, salt));
	if (voices > 0) start_voices(voices);

	// read-back in a tight loop
	io_wr(16'h343, 8'h44); io_wr(16'h345, 8'h04);
	for (pp = 0; pp < 4; pp = pp + 1)
		for (n = 0; n < 512; n = n + 1) begin
			io_wr(16'h343, 8'h43); io_wr(16'h344, n[7:0]); io_wr(16'h345, n[15:8]);
			io_rd(16'h347, v);
			if (v !== pat(n, salt)) begin
				bad_peek = bad_peek + 1;
				if (bad_peek <= 3) $display("    peek %05h: read %02h, expected %02h", 20'h40000 + n, v, pat(n, salt));
			end
		end

	// a poke and a peek of the same byte, back to back
	io_wr(16'h343, 8'h44); io_wr(16'h345, 8'h08);
	for (n = 0; n < 1024; n = n + 1) begin
		io_wr(16'h343, 8'h43); io_wr(16'h344, n[7:0]); io_wr(16'h345, n[15:8]);
		io_wr(16'h347, ~n[7:0]);
		io_rd(16'h347, v);
		if (v !== ~n[7:0]) begin
			bad_pair = bad_pair + 1;
			if (bad_pair <= 3) $display("    pair %05h: read %02h, expected %02h", 20'h80000 + n, v, ~n[7:0]);
		end
	end

	// an upload in a tight loop, verified afterwards at leisure
	io_wr(16'h343, 8'h44); io_wr(16'h345, 8'h0C);
	for (n = 0; n < 1024; n = n + 1) begin
		io_wr(16'h343, 8'h43); io_wr(16'h344, n[7:0]); io_wr(16'h345, n[15:8]);
		io_wr(16'h347, pat(n, salt ^ 8'h5A));
	end

	// (Voice registers are not checked here. In this simulation a voice register read returns the
	// row of whichever voice is being processed, with either wrapper and on an idle card, while the
	// same check on the FPGA never fails: GUSSVGA.COM, 23,000 write and read pairs per run. gf1.v
	// passes values between its clocked blocks with blocking assignments, which a simulator and
	// the synthesised logic need not order alike. The hardware tool is the reference for those.)

	if (voices > 0) stop_voices;
	for (n = 0; n < 1024; n = n + 1) begin
		peek(20'hC0000 + n, v);
		if (v !== pat(n, salt ^ 8'h5A)) begin
			bad_poke = bad_poke + 1;
			if (bad_poke <= 3) $display("    upload %05h: holds %02h, expected %02h", 20'hC0000 + n, v, pat(n, salt ^ 8'h5A));
		end
	end
	io_gap = 0;
	$display("quick accesses, %0d voices, %0d clocks between accesses: read-back %0d wrong of 2048, poke+peek %0d of 1024, upload %0d of 1024",
	         voices, gap, bad_peek, bad_pair, bad_poke);
	errors = errors + bad_peek + bad_pair + bad_poke;
end
endtask

initial begin
	ta[0]  = 20'h00000; tv[0]  = 8'hAA;
	ta[1]  = 20'h00001; tv[1]  = 8'h55;
	ta[2]  = 20'h00002; tv[2]  = 8'h12;
	ta[3]  = 20'h00007; tv[3]  = 8'h34;
	ta[4]  = 20'h00008; tv[4]  = 8'h56;
	ta[5]  = 20'h00100; tv[5]  = 8'h78;
	ta[6]  = 20'h3FFFF; tv[6]  = 8'h9A;
	ta[7]  = 20'h40000; tv[7]  = 8'hBC;
	ta[8]  = 20'h7FFFE; tv[8]  = 8'hDE;
	ta[9]  = 20'h80000; tv[9]  = 8'hF0;
	ta[10] = 20'hC0000; tv[10] = 8'h0F;
	ta[11] = 20'hFFFFF; tv[11] = 8'hC3;

	repeat (20) @(posedge clk);
	sd_init = 0;                     // the SDRAM's start-up (12,100 clocks of clk_sys) runs while the GF1 resets
	reset = 0; enable = 1;
	repeat (2000) @(posedge clk);

	// GF1 reset register: into reset, out of reset
	gus_reg8(8'h4C, 8'h00);
	repeat (4000) @(posedge clk);
	gus_reg8(8'h4C, 8'h01);
	repeat (4000) @(posedge clk);
	// the SDRAM's start-up is over by now (the first accesses wait for it): the waits that count start here
	mem_wait_max = 0;
	wait_max = 0;

	if (!$test$plusargs("quick")) begin
	run_pass(8'h00);
	run_pass(8'h11);

	// register reads: what the bus sees one clock after the wait ends (z486's adapter) against
	// the first clock without wait (ao486's bus)
	io_wr(16'h342, 8'h00);                              // voice 0
	io_wr(16'h343, 8'h8F); io_rd(16'h345, v); $display("read 8Fh (IRQ source) at 345h: late %02h, early %02h", v, early);
	io_wr(16'h343, 8'h80); io_rd(16'h345, v); $display("read 80h (voice control) at 345h: late %02h, early %02h", v, early);
	io_wr(16'h343, 8'h8D); io_rd(16'h345, v); $display("read 8Dh (ramp control) at 345h: late %02h, early %02h", v, early);
	io_wr(16'h343, 8'h8A); io_rd(16'h344, v); $display("read 8Ah (current address high) low byte at 344h: late %02h, early %02h", v, early);
	io_wr(16'h343, 8'h4C); io_rd(16'h345, v); $display("read 4Ch at 345h: late %02h, early %02h", v, early);
	io_wr(16'h343, 8'h4C); io_rd(16'h344, v); $display("read 4Ch at 344h: late %02h, early %02h", v, early);
	io_rd(16'h246, v); $display("read 246h (IRQ status): late %02h, early %02h", v, early);

	dma_upload(16'h0010, 16, 8'h00);
	dma_upload(16'h0020, 16, 8'h40);
	$display("after the DMA uploads: %0d errors", errors);
	end

	// 40 clocks between accesses is what z486 manages in a tight loop
	quick_access(0, 40, 8'h00);           // card idle
	quick_access(14, 40, 8'h10);          // voices playing
	quick_access(14, 12, 8'h40);          // faster than the CPU can

	// a DMA upload while the voices play
	start_voices(14);
	dma_upload(16'h0050, 200, 8'h21);
	$display("after the DMA upload with voices playing: %0d errors", errors);

	// chip clock: nominal number of transitions per second, voices playing
	t0 = $realtime; t0_tr = transitions;
	repeat (CLK_RATE / 200) @(posedge clk);          // 5 ms
	t1 = $realtime;
	rate = (transitions - t0_tr) / ((t1 - t0) * 1.0e-9);
	stop_voices;
	$display("chip clock: %0d transitions per second (nominal 19756800), memory requests %0d, SDRAM reads %0d, writes %0d",
	         $rtoi(rate), req_count, chip.reads, chip.writes);
	if (rate < 19756800.0 * 0.999 || rate > 19756800.0 * 1.001) begin
		errors = errors + 1;
		$display("  chip clock rate off");
	end
	$display("longest wait of the chip clock for the memory: %0d GUS clocks; SDRAM refreshes %0d, longest gap %0d ns (7812 allowed); SDRAM protocol errors %0d",
	         mem_wait_max, chip.refreshes, $rtoi(chip.ref_gap_max), chip.errors);
	errors = errors + chip.errors;
	if (chip.ref_gap_max > 7812.0) begin errors = errors + 1; $display("  refresh too far apart"); end
	if (errors == 0) $display("PASS");
	else $display("FAIL: %0d errors", errors);
	$finish;
end

endmodule
