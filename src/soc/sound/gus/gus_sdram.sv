// GUS sample memory in the SDRAM module, as in ao486: one megabyte at the module's address 0, read and
// written one 16-bit word at a time by ao486's controller (gus_sdram_ctrl.sv, Sorgelig's MT48LC16M16
// controller from ao486's GUS). The module is the card's alone, so an access takes a fixed handful of
// clocks (a refresh in between adds a few more), whatever the CPU is doing.
//
// The request side is gus.sv's: mem_req is held, with address and data stable, until mem_ack (one
// clock). A read answers the 16-bit word that holds the byte at mem_addr (low byte = even address);
// a byte write writes the byte at mem_addr from mem_wdata[7:0], a word write (mem_word) both bytes of
// the word at mem_addr (even).
//
// The controller takes a request on the rising edge of rd or we and drops ready one clock later; ready
// comes back when the read data is there or the write has been issued. A read of the word read last
// answers at once, without ready dropping (the controller keeps that word). So: raise rd or we, wait
// three clocks, then wait for ready; rd and we go low again with the answer, so every request is a new
// edge.

module gus_sdram #(parameter CYCLES_PER_REFRESH = 780)
(
	input             clk,
	input             init,           // (re)initialise the SDRAM: while the clock is not yet stable

	input             mem_req,
	input             mem_we,
	input             mem_word,
	input      [19:0] mem_addr,
	input      [15:0] mem_wdata,
	output reg [15:0] mem_rdata,
	output reg        mem_ack,

	output            SDRAM_CLK,
	output            SDRAM_CKE,
	output     [12:0] SDRAM_A,
	output      [1:0] SDRAM_BA,
	inout      [15:0] SDRAM_DQ,
	output            SDRAM_DQML,
	output            SDRAM_DQMH,
	output            SDRAM_nCS,
	output            SDRAM_nCAS,
	output            SDRAM_nRAS,
	output            SDRAM_nWE
);

reg         rd = 1'b0, we = 1'b0;
reg   [1:0] st = 2'd0;
reg  [14:0] wake = 15'd0;   // the controller's start-up (12,100 clocks after init) must be over first
wire        ready;
wire [15:0] dout;

always @(posedge clk) begin
	mem_ack <= 1'b0;
	if (~wake[14]) wake <= wake + 1'd1;
	if (init) begin
		rd   <= 1'b0;
		we   <= 1'b0;
		st   <= 2'd0;
		wake <= 15'd0;
	end
	else case (st)
		2'd0: if (mem_req & ~mem_ack & wake[14]) begin    // mem_req is still up in the clock after the answer
			rd <= ~mem_we;
			we <=  mem_we;
			st <= 2'd1;
		end
		2'd1: st <= 2'd2;                       // the controller sees the edge, ready drops
		2'd2: st <= 2'd3;
		2'd3: if (ready) begin
			mem_rdata <= dout;
			mem_ack   <= 1'b1;
			rd        <= 1'b0;
			we        <= 1'b0;
			st        <= 2'd0;
		end
	endcase
end

gus_sdram_ctrl #(.CYCLES_PER_REFRESH(CYCLES_PER_REFRESH)) ctrl
(
	.init       (init),
	.clk        (clk),
	.SDRAM_DQ   (SDRAM_DQ),
	.SDRAM_A    (SDRAM_A),
	.SDRAM_DQML (SDRAM_DQML),
	.SDRAM_DQMH (SDRAM_DQMH),
	.SDRAM_BA   (SDRAM_BA),
	.SDRAM_nCS  (SDRAM_nCS),
	.SDRAM_nWE  (SDRAM_nWE),
	.SDRAM_nRAS (SDRAM_nRAS),
	.SDRAM_nCAS (SDRAM_nCAS),
	.SDRAM_CKE  (SDRAM_CKE),
	.SDRAM_CLK  (SDRAM_CLK),
	.addr       ({5'd0, mem_addr}),
	.dout       (dout),
	.din        (mem_word ? mem_wdata : {mem_wdata[7:0], mem_wdata[7:0]}),
	.we         (we),
	.rd         (rd),
	.refresh    (1'b0),
	.word       (mem_word),
	.ready      (ready)
);

endmodule
