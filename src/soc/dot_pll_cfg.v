// dot_pll_cfg: the dot-clock PLL's reconfiguration (rtl/pll_video.v).
//
// The DPRIO work is done by the framework's own cut-down reconfiguration core,
// sys/pll_cfg/pll_cfg_hdmi.v ("original file was altera_pll_reconfig_core.v, not needed
// functionality was cut out"), the one that retunes the HDMI PLL in every MiSTer build:
// about 220 ALMs against about 1,240 for the full altera_pll_reconfig IP
// (sys/pll_cfg/pll_cfg.v), which this block used from 2026-10-13 to 2026-12-08. It takes
// the same Avalon writes; it has no read path, which this block does not use. The table
// machine below sends, per request, six writes (waitrequest mode, N bypassed, M = 18, K,
// the output counter without bypass, with the odd-division bit when its high and low
// counts differ (the 40 MHz family's /23 = 12 + 11), start), each when the core is not
// holding waitrequest, which it does until the DPRIO sequence is through and the PLL has
// relocked. The test ports rb_c0a / rb_c0b stay at zero.
//
// Which counter: the PLL's output sits on physical counter 5 (PLLOUTPUTCOUNTER_..._Y5 in
// the fit report, for this PLL and for the HDMI PLL alike), DPRIO register 05h. The full
// IP gets there through its counter-select cells (lcell_cnt_sel_*), which the fitter
// rewrites so that the user's "counter 0" becomes 5; the cut-down core writes counter 5
// always. That is why three own drivers and a one-counter cut of the IP failed on
// 2026-10-13: they wrote DPRIO 00h, counter 0. The value landed and read back, and the
// output never changed. CHECK AFTER A FRAMEWORK UPDATE OR A CHANGE TO pll_video: the
// fit report must still show the output counter at Y5, and harness pllrate_check.py
// must show every clock family at its rate on the card.
//
// Measured on the card on 2026-12-08 (seed 1 of the first build with this core): 13h
// 70.6 Hz, 12h 59.7, 800x600 53.1, 1024x768 61.7, 24 bpp 59.7; a PLL left at its
// power-up output would give 79, 67, 43, 26 and 23.
module dot_pll_cfg
(
	input             clk,              // the PLL's management clock (50 MHz); it is also the DPRIO clock
	input             req,              // level: reconfigure to the values below (edge-detected)
	input       [7:0] c0_hi,            // C0 high and low counts (even divider: both div/2; odd: low = high - 1)
	input       [7:0] c0_lo,
	input      [31:0] m_frac,           // K: the fractional part of M, 32 bits
	output reg        busy,             // 1 from the request to the end of the sequence and the read-back
	output            ready,            // 1 when the core takes requests (initialized, the PLL locked, idle)
	output            locked,           // the PLL's lock, synchronized
	output reg [15:0] rb_c0a,           // the C0 register read back at 00h after the last request
	output reg [15:0] rb_c0b,           // the same at 11h (the other half of a DPRIO pair's map)
	output     [63:0] reconfig_to_pll,
	input      [63:0] reconfig_from_pll
);

wire        mgmt_waitrequest;
reg         mgmt_write = 1'b0;
reg         mgmt_read  = 1'b0;        // unused: the cut-down core has no read path
reg   [5:0] mgmt_address = 6'd0;
reg  [31:0] mgmt_writedata = 32'd0;

pll_cfg_hdmi core                      // the framework's cut-down reconfiguration core, untouched (sys/pll_cfg)
(
	.mgmt_clk          (clk),
	.mgmt_reset        (1'b0),
	.mgmt_waitrequest  (mgmt_waitrequest),
	.mgmt_write        (mgmt_write),
	.mgmt_address      (mgmt_address),
	.mgmt_writedata    (mgmt_writedata),
	.reconfig_to_pll   (reconfig_to_pll),
	.reconfig_from_pll (reconfig_from_pll)
);

assign ready = ~mgmt_waitrequest;

reg [1:0] lock_s = 2'b00;
always @(posedge clk) lock_s <= {lock_s[0], reconfig_from_pll[16]};
assign locked = lock_s[1];

// ---- the table machine: one Avalon transaction every other step while the core is not waiting
localparam MODE_REG = 6'd0, STATUS_REG = 6'd1, START_REG = 6'd2, N_REG = 6'd3, M_REG = 6'd4, C_REG = 6'd5,
           DSM_REG = 6'd7, ANY_DPRIO = 6'h20;
reg  [4:0] step = 5'd0;                 // 0: idle
reg        req_d = 1'b0;
reg  [7:0] c0_hi_r, c0_lo_r;
reg [31:0] k_r;

initial begin
	busy   = 1'b0;
	rb_c0a = 16'd0;
	rb_c0b = 16'd0;
end

reg        pending = 1'b0;              // a request taken, the sequence not started yet (the core may be waiting)

always @(posedge clk) begin
	req_d      <= req;
	mgmt_write <= 1'b0;
	mgmt_read  <= 1'b0;
	if (step == 5'd0) begin
		if (pending && !mgmt_waitrequest) begin
			pending <= 1'b0;
			step    <= 5'd1;
		end
		else if (!pending) busy <= 1'b0;
	end
	else if (!mgmt_waitrequest) begin
		step <= (step == 5'd12) ? 5'd0 : step + 1'd1;
		case (step)
			5'd1:  begin mgmt_address <= MODE_REG;  mgmt_writedata <= 32'd0;                                   mgmt_write <= 1'b1; end   // waitrequest mode
			5'd3:  begin mgmt_address <= N_REG;     mgmt_writedata <= 32'h0001_0000;                           mgmt_write <= 1'b1; end   // N bypassed (/1)
			5'd5:  begin mgmt_address <= M_REG;     mgmt_writedata <= 32'h0000_0909;                           mgmt_write <= 1'b1; end   // M = 18 (9 + 9)
			5'd7:  begin mgmt_address <= DSM_REG;   mgmt_writedata <= k_r;                                     mgmt_write <= 1'b1; end   // K
			5'd9:  begin mgmt_address <= C_REG;     mgmt_writedata <= {14'd0, c0_hi_r != c0_lo_r, 1'b0, c0_hi_r, c0_lo_r}; mgmt_write <= 1'b1; end   // C0: counter 0, no bypass, odd division when high != low
			5'd11: begin mgmt_address <= START_REG; mgmt_writedata <= 32'd0;                                   mgmt_write <= 1'b1; end   // start: the core holds waitrequest until done and locked
			// No read-back here: builds 6 to 8 read the DPRIO registers back a few clocks after the last write,
			// while the block was still shifting the new configuration into the PLL, and the PLL never took it;
			// the core's own read path is only blocked while its state machine waits for lock, and it leaves
			// that state at once if the PLL has not dropped lock yet. The test ports stay, at zero.
			default: ;
		endcase
	end
	if (req && !req_d) begin             // last, so that busy rises even when the idle branch cleared it this clock
		c0_hi_r <= c0_hi; c0_lo_r <= c0_lo; k_r <= m_frac;
		pending <= 1'b1;
		busy    <= 1'b1;
	end
end

endmodule
