// tb_svga_linebuf_dotdiv.sv - which pixel the native line fetcher shows on each clock enable of a dot.
//   iverilog -g2012 -o /tmp/tb_lb tests/tb_svga_linebuf_dotdiv.sv src/soc/svga_linebuf.sv && vvp /tmp/tb_lb
// A 320-pixel 16bpp line (10Dh/10Eh) with the dot clock divided (a dot lasts two ce_pix), and a 640-pixel one
// without. A fake DDR3 answers the fetches with pixel p = p (565, so the index can be read back from rgb).
// vga.v takes the colour at every ce_pix (fb_rgb_q <= fb_rgb), so rgb is sampled in the ce_pix cycle: both clocks
// of dot x must show pixel x. Up to release 21 the second clock showed pixel x+1 (flynnsbit's 180d366).
//
// Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence.
`timescale 1ns/1ps
module tb;
reg clk = 0; always #5 clk = ~clk;
reg reset = 1, enable = 0, ce_pix = 0, not_displaying = 1, vsync = 0, dotdiv = 1;
reg [8:0] width_words = 9'd40, stride_words = 9'd80;
wire [7:0] pixel; wire [23:0] rgb; wire pix_ce;
wire [28:0] ddr_addr; wire ddr_rd; wire [7:0] ddr_burstcnt; wire owner;
reg [63:0] ddr_dout = 0; reg ddr_dout_ready = 0; reg ddr_busy = 0;

svga_linebuf dut (.clk(clk), .reset(reset), .enable(enable), .bpp(2'd1), .fmt16(2'd0),
	.ce_pix(ce_pix), .not_displaying(not_displaying), .vsync(vsync), .doublescan(1'b0), .rep2(1'b0),
	.dotdiv(dotdiv), .start_addr(20'd0), .stride_words(stride_words), .width_words(width_words),
	.pixel(pixel), .rgb(rgb), .pix_ce(pix_ce),
	.ddr_addr(ddr_addr), .ddr_rd(ddr_rd), .ddr_burstcnt(ddr_burstcnt), .ddr_dout(ddr_dout),
	.ddr_dout_ready(ddr_dout_ready), .ddr_busy(ddr_busy), .owner(owner));

localparam [28:0] BASE = 29'h07F0_0000;
// fake DDR3: a burst accepted in the cycle ddr_rd is high and ddr_busy low, answered 4 clocks later
integer pend = 0, nxt = 0, wait_c = 0;
integer linewords;
always @(posedge clk) begin
	ddr_dout_ready <= 0;
	if (ddr_rd && !ddr_busy && pend == 0) begin pend <= ddr_burstcnt; nxt <= ddr_addr - BASE; wait_c <= 4; end
	else if (pend > 0) begin
		if (wait_c > 0) wait_c <= wait_c - 1;
		else begin
			// word w of the framebuffer, pixel index within its line: (w mod stride) * 4 + i
			ddr_dout_ready <= 1;
			ddr_dout <= { 16'((nxt % linewords) * 4 + 3), 16'((nxt % linewords) * 4 + 2),
			              16'((nxt % linewords) * 4 + 1), 16'((nxt % linewords) * 4) };
			nxt <= nxt + 1; pend <= pend - 1;
		end
	end
end

// the index back from rgb (565: b = p[10:5] in rgb[15:10], c = p[4:0] in rgb[23:19])
function integer idx(input [23:0] c); idx = {c[15:10], c[23:19]}; endfunction

integer errors = 0, checked = 0;
integer ce_n;               // clock enables since the window opened
integer dots, cpd;          // dots in the line, clock enables per dot
task run_line(input integer ndots, input integer per_dot);
	integer k, d, ph, shown;
	begin
		// blanking: 100 clock enables, every third clock
		for (k = 0; k < 100; k = k + 1) begin
			@(posedge clk); ce_pix <= 0; @(posedge clk); @(posedge clk); ce_pix <= 1;
		end
		@(posedge clk); ce_pix <= 0;
		not_displaying <= 0;
		for (k = 0; k < ndots * per_dot; k = k + 1) begin
			@(posedge clk); @(posedge clk);
			ce_pix <= 1;
			@(negedge clk);          // the ce_pix cycle: what vga.v latches at the coming edge
			d = k / per_dot; ph = k % per_dot; shown = idx(rgb);
			checked = checked + 1;
			if (shown != d) begin
				errors = errors + 1;
				if (errors <= 12) $display("  dot %0d clock %0d of %0d: pixel %0d shown", d, ph + 1, per_dot, shown);
			end
			@(posedge clk); ce_pix <= 0;
		end
		@(posedge clk); not_displaying <= 1;
	end
endtask

initial begin
	repeat (4) @(posedge clk);
	reset <= 0; enable <= 1;
	// 320 pixels, dot clock divided
	linewords = 80; dotdiv <= 1; width_words <= 40; stride_words <= 80;
	@(posedge clk); vsync <= 1; repeat (20) @(posedge clk); vsync <= 0;
	repeat (400) @(posedge clk);         // lines 0 and 1 fetched
	$display("320 pixels, dotdiv (10Dh/10Eh):");
	run_line(320, 2);
	run_line(320, 2);
	$display("  %0d clock enables checked, %0d wrong", checked, errors);
	begin : div0
		integer e1; e1 = errors; checked = 0;
		linewords = 160; dotdiv <= 0; width_words <= 80; stride_words <= 160;
		@(posedge clk); vsync <= 1; repeat (20) @(posedge clk); vsync <= 0;
		repeat (800) @(posedge clk);
		$display("640 pixels, no dotdiv (111h):");
		run_line(640, 1);
		$display("  %0d clock enables checked, %0d wrong", checked, errors - e1);
	end
	$display("tb_svga_linebuf_dotdiv: %s", errors == 0 ? "PASS" : "FAIL");
	$finish;
end
endmodule
