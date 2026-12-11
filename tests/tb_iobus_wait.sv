// The fork's io_wait input of iobus_adapter: the selected peripheral holds the byte's
// wait state (the Gravis UltraSound does, while it reads its sample memory from the DDR3).
// Checked against upstream's wait states of 2026-12 (the OPL wait counter, cycles that end
// from the wait state):
//   1. a read held for 7 clocks returns the byte the peripheral shows when it lets go,
//      and the cycle does not end before that;
//   2. a two-byte write held on its first byte gives two separate strobes, the second
//      only after the release;
//   3. without io_wait a read takes the same number of clocks as before the hold existed;
//   4. an FM port still gets its longer cycle.
//
//   iverilog -g2012 -o tb_iobus_wait tb_iobus_wait.sv ../src/iobus_adapter.sv && vvp tb_iobus_wait
`timescale 1ns/1ps

module tb_iobus_wait;

reg clk = 1'b0;
reg reset_n = 1'b0;
always #5 clk = ~clk;

reg  [31:2] cpu_addr = '0;
reg   [3:0] cpu_be = '0;
reg  [31:0] cpu_din = '0;
wire [31:0] cpu_dout;
reg         cpu_io_rd = 1'b0;
reg         cpu_io_wr = 1'b0;
wire        cpu_io_ready;
wire [15:0] io_address;
wire        io_read;
wire        io_write;
wire  [7:0] io_writedata;
reg   [7:0] io_readdata = 8'hEE;
wire        io_wait;

iobus_adapter #(.CLOCK_RATE_HZ(85_000_000)) dut (
	.clk(clk), .reset_n(reset_n),
	.cpu_addr(cpu_addr), .cpu_be(cpu_be), .cpu_din(cpu_din), .cpu_dout(cpu_dout),
	.cpu_io_rd(cpu_io_rd), .cpu_io_wr(cpu_io_wr), .cpu_io_ready(cpu_io_ready),
	.io_address(io_address), .io_address_next(), .io_address_load(),
	.io_read(io_read), .io_write(io_write), .io_writedata(io_writedata),
	.io_readdata(io_readdata), .io_wait(io_wait),
	.ide_address(), .ide_read(), .ide_write(), .ide_writedata(), .ide_readdata(32'h0),
	.ide_32(), .ide_hold(1'b0),
	.vga_wr_pending(1'b0),
	.direct_readdata(8'hFF), .direct_handled(1'b0)
);

// A peripheral that needs HOLD clocks: its wait is up in the clock of the strobe already
// (combinational, as the GUS's is), and the read byte appears when it lets go.
integer hold = 0;          // clocks of wait per strobe, 0 = none
integer left = 0;
reg     busy = 1'b0;
assign  io_wait = (hold != 0) && ((io_read | io_write) || busy);
integer strobes = 0;
integer clocks = 0;
reg [15:0] strobe_addr [0:7];
reg  [7:0] strobe_data [0:7];
integer    strobe_at   [0:7];
integer    release_at = 0;
reg        prev_wr = 1'b0;

always @(posedge clk) begin
	clocks <= clocks + 1;
	prev_wr <= io_write;
	if (io_read | io_write) begin
		if (io_write && prev_wr) begin $display("FAIL: two bytes merged into one write strobe"); $finish; end
		strobe_addr[strobes] <= io_address;
		strobe_data[strobes] <= io_writedata;
		strobe_at[strobes]   <= clocks;
		strobes <= strobes + 1;
		if (hold > 1) begin busy <= 1'b1; left <= hold - 1; io_readdata <= 8'hEE; end
		else begin io_readdata <= 8'hA5 ^ io_address[7:0]; release_at <= clocks; end
	end else if (busy) begin
		if (left == 1) begin busy <= 1'b0; io_readdata <= 8'hA5 ^ io_address[7:0]; release_at <= clocks; end
		left <= left - 1;
	end
end

integer t0, took, errors = 0;
reg [31:0] got;

task automatic cycle(input rd, input [15:0] port, input [3:0] be, input [31:0] data);
	begin
		@(posedge clk);
		cpu_addr <= port[15:2]; cpu_be <= be; cpu_din <= data;
		cpu_io_rd <= rd; cpu_io_wr <= ~rd;
		t0 = clocks;
		@(posedge clk);
		while (!cpu_io_ready) begin
			@(posedge clk);
			if (clocks - t0 > 2000) begin $display("FAIL: the cycle never ended"); $finish; end
		end
		took = clocks - t0;
		got = cpu_dout;
		cpu_io_rd <= 1'b0; cpu_io_wr <= 1'b0;
		repeat (4) @(posedge clk);
	end
endtask

task automatic check(input cond, input [8*72-1:0] what);
	begin
		if (cond) $display("PASS: %0s", what);
		else begin $display("FAIL: %0s", what); errors = errors + 1; end
	end
endtask

integer plain_read, held_read, fm_read, ready_at;

initial begin
	repeat (4) @(posedge clk);
	reset_n <= 1'b1;
	repeat (4) @(posedge clk);

	// 3. no wait: a one-byte read of a GUS port
	hold = 0; strobes = 0;
	cycle(1'b1, 16'h0347, 4'b1000, 32'h0);
	plain_read = took;
	check(strobes == 1 && strobe_addr[0] == 16'h0347, "plain read: one strobe at 347h");
	check(got[31:24] == (8'hA5 ^ 8'h47), "plain read: the byte arrives in lane 3");

	// 1. the same read, held for 7 clocks
	hold = 7; strobes = 0;
	cycle(1'b1, 16'h0347, 4'b1000, 32'h0);
	held_read = took;
	ready_at = t0 + took;
	check(strobes == 1, "held read: still one strobe");
	check(got[31:24] == (8'hA5 ^ 8'h47), "held read: the byte shown at the release, not the one before");
	check(ready_at > release_at, "held read: the cycle ends after the release");
	check(held_read == plain_read + 7, "held read: seven clocks longer than the plain one");

	// 2. a two-byte write, each byte held for 5 clocks
	hold = 5; strobes = 0;
	cycle(1'b0, 16'h0344, 4'b0011, 32'h0000_BEEF);
	check(strobes == 2, "held write: two strobes");
	check(strobe_addr[0] == 16'h0344 && strobe_data[0] == 8'hEF, "held write: first byte EFh at 344h");
	check(strobe_addr[1] == 16'h0345 && strobe_data[1] == 8'hBE, "held write: second byte BEh at 345h");
	check(strobe_at[1] - strobe_at[0] >= 6, "held write: the second strobe waits for the first byte");

	// 4. an FM port without wait: upstream's ISA-length cycle is still there
	hold = 0; strobes = 0;
	cycle(1'b1, 16'h0388, 4'b0001, 32'h0);
	fm_read = took;
	check(fm_read > plain_read + 100, "FM port read: the long ISA cycle (about 128 clocks at 85 MHz)");
	check(got[7:0] == (8'hA5 ^ 8'h88), "FM port read: the byte");

	$display("clocks per cycle: plain read %0d, held read %0d, FM read %0d", plain_read, held_read, fm_read);
	if (errors == 0) $display("ALL PASSED");
	else $display("%0d FAILED", errors);
	$finish;
end

endmodule
