/*
 * Copyright (c) 2014, Aleksander Osman
 * All rights reserved.
 * 
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 * 
 * * Redistributions of source code must retain the above copyright notice, this
 *   list of conditions and the following disclaimer.
 * 
 * * Redistributions in binary form must reproduce the above copyright notice,
 *   this list of conditions and the following disclaimer in the documentation
 *   and/or other materials provided with the distribution.
 * 
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 * AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
 * SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
 * CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
 * OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
 * OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

// One 64 KiB VGA plane. USE_URAM is valid only when clk_sys and clk_vga are
// the same clock; the KV260 system satisfies that contract. Keeping this
// selection local to the VGA planes avoids changing the palette/DAC memories
// or any other shared dual-clock RAM.
module vga_plane_ram #(
	parameter USE_URAM = 1'b0
)(
	input               clk_sys,
	input               clk_vga,
	input      [15:0]   host_address,
	input       [7:0]   host_writedata,
	input               host_write,
	output      [7:0]   host_readdata,
	input      [15:0]   video_address,
	input               video_enable,
	output      [7:0]   video_readdata
);

generate
	if (USE_URAM) begin : uram
`ifdef Z486_XILINX
		// UltraRAM is physically 4096x72. Pack eight consecutive VGA bytes
		// into each 64-bit word so a 64 KiB plane uses two URAMs rather than
		// sixteen narrow, mostly-empty blocks. Delaying the byte selectors
		// preserves the original one-clock read latency and enable behavior.
		wire [63:0] host_word_q;
		wire [63:0] video_word_q;
		reg [2:0] host_byte;
		reg [2:0] video_byte;
		wire [7:0] host_we = host_write ? (8'b00000001 << host_address[2:0]) : 8'd0;

		always @(posedge clk_sys) begin
			if (!host_write) host_byte <= host_address[2:0];
			if (video_enable) video_byte <= video_address[2:0];
		end

		assign host_readdata = host_word_q[host_byte*8 +: 8];
		assign video_readdata = video_word_q[video_byte*8 +: 8];

		xpm_memory_tdpram #(
			.ADDR_WIDTH_A(13),
			.ADDR_WIDTH_B(13),
			.AUTO_SLEEP_TIME(0),
			.BYTE_WRITE_WIDTH_A(8),
			.BYTE_WRITE_WIDTH_B(8),
			.CLOCKING_MODE("common_clock"),
			.ECC_MODE("no_ecc"),
			.MEMORY_INIT_FILE("none"),
			.MEMORY_INIT_PARAM(""),
			.MEMORY_OPTIMIZATION("true"),
			.MEMORY_PRIMITIVE("ultra"),
			.MEMORY_SIZE(64 * 8192),
			.MESSAGE_CONTROL(0),
			.READ_DATA_WIDTH_A(64),
			.READ_DATA_WIDTH_B(64),
			.READ_LATENCY_A(1),
			.READ_LATENCY_B(1),
			.READ_RESET_VALUE_A("0"),
			.READ_RESET_VALUE_B("0"),
			.RST_MODE_A("SYNC"),
			.RST_MODE_B("SYNC"),
			.SIM_ASSERT_CHK(0),
			.USE_EMBEDDED_CONSTRAINT(0),
			.USE_MEM_INIT(0),
			.WAKEUP_TIME("disable_sleep"),
			.WRITE_DATA_WIDTH_A(64),
			.WRITE_DATA_WIDTH_B(64),
			.WRITE_MODE_A("no_change"),
			.WRITE_MODE_B("no_change")
		) ram (
			.clka(clk_sys),
			.ena(1'b1),
			.wea(host_we),
			.addra(host_address[15:3]),
			.dina({8{host_writedata}}),
			.douta(host_word_q),
			.regcea(1'b1),
			.rsta(1'b0),
			.clkb(clk_sys),
			.enb(video_enable),
			.web(8'd0),
			.addrb(video_address[15:3]),
			.dinb(64'd0),
			.doutb(video_word_q),
			.regceb(1'b1),
			.rstb(1'b0),
			.sleep(1'b0),
			.injectsbiterra(1'b0),
			.injectdbiterra(1'b0),
			.injectsbiterrb(1'b0),
			.injectdbiterrb(1'b0),
			.sbiterra(),
			.dbiterra(),
			.sbiterrb(),
			.dbiterrb()
		);
`else
		// Simulation and non-Xilinx builds retain the behavioral dual-clock
		// model; USE_URAM is enabled only by the KV260 synthesis wrapper.
		dpram_difclk #(16,8) ram (
			.clk_a(clk_sys),
			.clk_b(clk_vga),
			.address_a(host_address),
			.data_a(host_writedata),
			.wren_a(host_write),
			.enable_a(1'b1),
			.q_a(host_readdata),
			.address_b(video_address),
			.data_b(8'd0),
			.wren_b(1'b0),
			.enable_b(video_enable),
			.q_b(video_readdata)
		);
`endif
	end else begin : default_ram
		dpram_difclk #(16,8) ram (
			.clk_a(clk_sys),
			.clk_b(clk_vga),
			.address_a(host_address),
			.data_a(host_writedata),
			.wren_a(host_write),
			.enable_a(1'b1),
			.q_a(host_readdata),
			.address_b(video_address),
			.data_b(8'd0),
			.wren_b(1'b0),
			.enable_b(video_enable),
			.q_b(video_readdata)
		);
	end
endgenerate

endmodule

module vga #(
	parameter USE_URAM = 1'b0,
	parameter ONDEMAND_SCANOUT = 1'b0
)
(
	input               clk_sys,
	input               rst_n,

	//avalon slave vga io
	input       [3:0]   io_address,
	input               io_read,
	output reg  [7:0]   io_readdata,
	input               io_write,
	input       [7:0]   io_writedata,
	input               io_b_cs,
	input               io_c_cs,
	input               io_d_cs,

	//avalon slave vga memory
	input      [16:0]   mem_address,
	input               mem_read,
	output      [7:0]   mem_readdata,
	input               mem_write,
	input       [7:0]   mem_writedata,
	// Chain-4 dword write: byte i to plane i at one plane address, in one
	// cycle. Valid only while mem_dword_write_ok (the graphics controller
	// passes host data unchanged), otherwise the host writes byte by byte.
	input               mem_write_dword,
	input      [31:0]   mem_writedata_dword,
	output              mem_dword_write_ok,

	//interrupt (IRQ2)
	output              irq,

	input               clk_vga,
	input      [27:0]   clock_rate_vga,
	input               dotclk,            // the dot-clock PLL (asynchronous to clk_vga)
	input               dotclk_valid,      // 1: dotclk runs at the rate vga_dot_rate asks for, settled
	output reg  [2:0]   vga_dot_rate,      // dot-clock family this mode wants: 0 25.175, 1 28.322, 2 32.5, 3 35.9, 4 65 MHz, 5 the 24bpp rate, 6 40 MHz
	output              vga_dot_slaved,    // 1: the pixel enable follows dotclk (0: the fractional divider of clk_vga)

	//vga
	output              vga_ce,
	output              vga_dot_ce,        // one cycle per dot; vga_ce marks the pixels among them (every dot, one in three in 24bpp)
	input               vga_f60,
	output      [2:0]   vga_memmode,
	output reg          vga_blank_n,
	output reg          vga_off,
	output reg          vga_horiz_sync,
	output reg          vga_vert_sync,
	output              vga_hsync_neg,  // Misc Output bit 6: 1 = negative hsync polarity
	output              vga_vsync_neg,  // Misc Output bit 7: 1 = negative vsync polarity
	output reg  [7:0]   vga_r,
	output reg  [7:0]   vga_g,
	output reg  [7:0]   vga_b,

	output reg [17:0]   vga_pal_d,
	output reg  [7:0]   vga_pal_a,
	output reg          vga_pal_we,
	output              vga_dac_565,        // HiColor DAC command register says 5:6:5 (else 5:5:5) for 16bpp

	output reg [19:0]   vga_start_addr,
	output reg  [5:0]   vga_wr_seg,
	output reg  [5:0]   vga_rd_seg,
	output reg  [8:0]   vga_width,
	output reg  [8:0]   vga_stride,
	output reg [10:0]   vga_height,
	output reg  [3:0]   vga_flags,
	output              vga_chain4,
	output      [3:0]   vga_map_mask,
	output      [1:0]   vga_read_plane,
	output      [1:0]   vga_write_mode,

	input               vga_lores,
	input               vga_border,
	input               vga_tvmode,        // TV output on: overscan border hidden, rows from the retrace start blanked
	input               vga_vstretch,      // TV output: pad frames shorter than 524 rows to 524 (60 Hz at 31.5 kHz)
	input               vga_vzoom,         // TV output: show every 5th display scanline twice (6/5 vertical zoom) when the picture is under 460 lines
	input               vga_vodd,          // TV output: make the padded frame an odd number of rows (interlace) instead of even

	// native SVGA (8bpp framebuffer) support: raster-stage timing out, fetched pixel in
	output              vga_lf_ce,          // dot clock enable
	output              vga_lf_nd,          // 1 outside the display window (same stage as the DAC index mux)
	output              vga_lf_vsync,       // vertical sync, active high
	output              vga_lf_doublescan,
	output              vga_lf_dotdiv,      // sequencer dot clock divided by two (a dot lasts two ce)
	output              vga_lf_rep2,        // TV zoom: the scanline two ahead repeats the one ahead (fetch it again)
	input               fb_native,          // 1: take the DAC index from fb_pixel inside the display window (8bpp)
	input       [7:0]   fb_pixel,
	input               fb_native16,        // 1: 16/24bpp framebuffer rendered natively: fb_rgb bypasses the palette
	input               fb_native24,        // 1: ... and it is the 24bpp mode (3 dots per pixel, 3x dot clock)
	input      [23:0]   fb_rgb,
	input               fb_pix_ce,          // native 24bpp: a new pixel starts on this dot

	// Optional KV260 line-at-a-time renderer. Native CRTC timing continues
	// independently for guest-visible status, IRQ, and blink behavior.
	input               scanline_req_valid,
	output              scanline_req_ready,
	input               scanline_frame_start,
	input      [10:0]   scanline_y,
	output     [10:0]   scanline_width,
	output     [10:0]   scanline_height,
	output reg [31:0]   scanline_native_frames,
	output reg          scanline_done
);

//------------------------------------------------------------------------------ io

wire io_b_read  = io_read  & io_b_cs;
wire io_b_write = io_write & io_b_cs;
wire io_c_read  = io_read  & io_c_cs;
wire io_c_write = io_write & io_c_cs;
wire io_d_read  = io_read  & io_d_cs;
wire io_d_write = io_write & io_d_cs;

assign vga_chain4    = seq_access_chain4;
assign vga_map_mask  = seq_map_write_enable;
assign vga_read_plane = graph_read_map_select;
assign vga_write_mode = graph_write_mode;

reg io_b_read_last;
always @(posedge clk_sys) if(~rst_n) io_b_read_last <= 1'b0; else if(io_b_read_last) io_b_read_last <= 1'b0; else io_b_read_last <= io_b_read;
wire io_b_read_valid = io_b_read && ~io_b_read_last;

reg io_c_read_last;
always @(posedge clk_sys) if(~rst_n) io_c_read_last <= 1'b0; else if(io_c_read_last) io_c_read_last <= 1'b0; else io_c_read_last <= io_c_read;
wire io_c_read_valid = io_c_read && ~io_c_read_last;

reg io_d_read_last;
always @(posedge clk_sys) if(~rst_n) io_d_read_last <= 1'b0; else if(io_d_read_last) io_d_read_last <= 1'b0; else io_d_read_last <= io_d_read;
wire io_d_read_valid = io_d_read && ~io_d_read_last;

reg mem_read_last;
always @(posedge clk_sys) if(~rst_n) mem_read_last <= 1'b0; else if(mem_read_last) mem_read_last <= 1'b0; else mem_read_last <= mem_read;
wire mem_read_valid = mem_read && ~mem_read_last;

//------------------------------------------------------------------------------ general io

wire general_io_write_misc = io_c_write && io_address == 4'h2;

//------------------------------------------------------------------------------ general data

reg general_vsync;
reg general_hsync;

reg general_odd_even_page;

reg [1:0] general_clock_select;

reg general_enable_ram;
reg general_io_space;

//------------------------------------------------------------------------------ general data write

always @(posedge clk_sys) if(general_io_write_misc) general_vsync <= io_writedata[7];
always @(posedge clk_sys) if(general_io_write_misc) general_hsync <= io_writedata[6];

always @(posedge clk_sys) if(general_io_write_misc) general_odd_even_page <= io_writedata[5];

always @(posedge clk_sys) if(general_io_write_misc) general_clock_select <= io_writedata[3:2];

always @(posedge clk_sys) if(general_io_write_misc) general_enable_ram <= io_writedata[1];
always @(posedge clk_sys) if(~rst_n) general_io_space <= 1'd0; else if(general_io_write_misc) general_io_space <= io_writedata[0];

//------------------------------------------------------------------------------ host_io_ignored

// Ignore 3Bx or 3Dx read/write depending on general_io_space
wire host_io_ignored = 
	(general_io_space    && (io_b_read_valid || io_b_write)) ||
	(~(general_io_space) && (io_d_read_valid || io_d_write));

//------------------------------------------------------------------------------ 6845 compatibility io

wire hercules_compatibility_io_write = io_b_write && io_address == 4'hF;

wire display_mode_control_io_write = (io_b_write || io_d_write) && ~host_io_ignored && io_address == 4'h8;

//------------------------------------------------------------------------------ 6845 compatibility data

// Hercules Compatibility
reg herc_window_enabled;   // enables setting the key
reg herc_2nd_page_enabled; // enables setting the key

wire et4k_window_enabled = herc_window_enabled & herc_2nd_page_enabled;

// Display Mode Control
reg dmc_bit_5_key;
reg dmc_bit_7_key;

//wire et4k_key = dmc_bit_5_key & dmc_bit_7_key;

// TODO: The "KEY" must be set in order to...
// - read Input Status Register Zero bits 5 and 6
// - read Feature Control Register bit 7
// - write to the Graphics Controller indices 0x08-0x0F registers
// - write CRTC indices above 0x18, except indices 0x33 and 0x35 (CRTC 0x35 is protected by CRTC 0x11 bit 7)

//------------------------------------------------------------------------------ 6845 compatibility data write

always @(posedge clk_sys) if(hercules_compatibility_io_write) herc_window_enabled   <= io_writedata[0];
always @(posedge clk_sys) if(hercules_compatibility_io_write) herc_2nd_page_enabled <= io_writedata[1];

always @(posedge clk_sys) if(display_mode_control_io_write && et4k_window_enabled) dmc_bit_5_key <= io_writedata[5];
always @(posedge clk_sys) if(display_mode_control_io_write && et4k_window_enabled) dmc_bit_7_key <= io_writedata[7];

//------------------------------------------------------------------------------ sequencer io

reg [2:0] seq_io_index;
always @(posedge clk_sys) if(~rst_n) seq_io_index <= 3'd0; else if(io_c_write && io_address == 4'h4) seq_io_index <= io_writedata[2:0];

wire seq_io_write = io_c_write && io_address == 4'h5;

//------------------------------------------------------------------------------ sequencer data

reg seq_async_reset_n;
reg seq_sync_reset_n;

reg seq_8dot_char;

reg seq_dotclock_divided;

reg seq_screen_disable; // Disables video output (blanks the screen) and turns off display data fetches, while CRTC synchronization pulses are maintained.

reg [3:0] seq_map_write_enable;

reg [2:0] seq_char_map_a; // depends on seq_access_256kb
reg [2:0] seq_char_map_b; // depends on seq_access_256kb

reg seq_access_256kb;
reg seq_access_odd_even_disabled;
reg seq_access_chain4;

// not implemented sequencer regs: 
reg seq_not_impl_shift_load_2;
reg seq_not_impl_shift_load_4;

//------------------------------------------------------------------------------ sequencer data write

always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd0) seq_async_reset_n <= io_writedata[0];
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd0) seq_sync_reset_n  <= io_writedata[1];

always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd1) seq_8dot_char        <= io_writedata[0];
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd1) seq_dotclock_divided <= io_writedata[3];
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd1) seq_screen_disable   <= io_writedata[5];

always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd2) seq_map_write_enable <= io_writedata[3:0];

always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd3) seq_char_map_a <= { io_writedata[4], io_writedata[1:0] };
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd3) seq_char_map_b <= { io_writedata[5], io_writedata[3:2] };

always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd4) seq_access_256kb             <= io_writedata[1];
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd4) seq_access_odd_even_disabled <= io_writedata[2];
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd4) seq_access_chain4            <= io_writedata[3];

always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd1) seq_not_impl_shift_load_2 <= io_writedata[2];
always @(posedge clk_sys) if(seq_io_write && seq_io_index == 3'd1) seq_not_impl_shift_load_4 <= io_writedata[4];

//------------------------------------------------------------------------------ sequencer data write (extended)

reg [7:0] seq_reg6, seq_reg7;
always @(posedge clk_sys) if(~rst_n) seq_reg6 <= 8'd0; else if(seq_io_write && seq_io_index == 3'd6) seq_reg6 <= io_writedata[7:0];
always @(posedge clk_sys) if(~rst_n) seq_reg7 <= 8'd0; else if(seq_io_write && seq_io_index == 3'd7) seq_reg7 <= io_writedata[7:0];

//------------------------------------------------------------------------------ sequencer data read

reg [7:0] host_io_read_seq;
always @(*) begin
	case(seq_io_index)
			0: host_io_read_seq = { 6'd0, seq_sync_reset_n, seq_async_reset_n };
			1: host_io_read_seq = { 2'd0, seq_screen_disable, seq_not_impl_shift_load_4, seq_dotclock_divided, seq_not_impl_shift_load_2, 1'b0, seq_8dot_char };
			2: host_io_read_seq = { 4'd0, seq_map_write_enable };
			3: host_io_read_seq = { 2'd0, seq_char_map_b[2], seq_char_map_a[2], seq_char_map_b[1:0], seq_char_map_a[1:0] };
			4: host_io_read_seq = { 4'd0, seq_access_chain4, seq_access_odd_even_disabled, seq_access_256kb, 1'b0 };
			6: host_io_read_seq = seq_reg6;
			7: host_io_read_seq = seq_reg7;
	default: host_io_read_seq = 0;
	endcase;
end

//------------------------------------------------------------------------------ crtc io

reg [5:0] crtc_io_index;
always @(posedge clk_sys) begin
	if(~rst_n)                                                                    crtc_io_index <= 6'd0;
	else if((io_b_write || io_d_write) && ~host_io_ignored && io_address == 4'h4) crtc_io_index <= io_writedata[5:0];
end

wire crtc_io_write = (io_b_write || io_d_write) && ~host_io_ignored && io_address == 4'd5;

// When crtc_protect is set, it prevents CRTC registers 0x0-0x7 and 0x35 from being written to, with the exception of
// - CRTC Register 0x07 bit 4
// - CRTC Register 0x35 bit 4, 7
reg crtc_protect;

//------------------------------------------------------------------------------ crtc data

reg [8:0]   crtc_horizontal_total;
reg [7:0]   crtc_horizontal_display_size;
reg [8:0]   crtc_horizontal_blanking_start;
reg [5:0]   crtc_horizontal_blanking_end;
reg [8:0]   crtc_horizontal_retrace_start;
reg [1:0]   crtc_horizontal_retrace_skew;
reg [4:0]   crtc_horizontal_retrace_end;

reg [10:0]  crtc_vertical_total;
reg [10:0]  crtc_vertical_retrace_start;
reg [3:0]   crtc_vertical_retrace_end;
reg [10:0]  crtc_vertical_display_size;
reg [10:0]  crtc_vertical_blanking_start;
reg [7:0]   crtc_vertical_blanking_end;

reg         crtc_vertical_doublescan;

reg [4:0]   crtc_row_preset;
reg [4:0]   crtc_row_max;
reg [4:0]   crtc_row_underline;

reg         crtc_cursor_off;
reg [4:0]   crtc_cursor_row_start;
reg [4:0]   crtc_cursor_row_end;
reg [1:0]   crtc_cursor_skew;

reg [19:0]  crtc_address_start;
reg [1:0]   crtc_address_byte_panning;
reg [8:0]   crtc_address_offset;
reg [19:0]  crtc_address_cursor;
reg         crtc_address_doubleword;
reg         crtc_address_byte;
reg         crtc_address_bit0;
reg         crtc_address_bit13;
reg         crtc_address_bit14;

reg         crtc_timing_enable; // 0 = Forces horizontal and vertical sync signals to be inactive. No other registers or outputs are affected.

reg [10:0]  crtc_line_compare;

reg         crtc_clear_vert_int;
reg         crtc_enable_vert_int;

//not implemented crtc regs:
reg [1:0]   crtc_not_impl_display_enable_skew;
reg         crtc_not_impl_5_refresh_cycles;
reg         crtc_not_impl_scan_line_clk_div_2;
reg         crtc_not_impl_address_clk_div_2;
reg         crtc_not_impl_address_clk_div_4;

//------------------------------------------------------------------------------ crtc data write

always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h00) crtc_horizontal_total[7:0]     <= io_writedata[7:0];
always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h01) crtc_horizontal_display_size   <= io_writedata[7:0];
always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h02) crtc_horizontal_blanking_start[7:0] <= io_writedata[7:0];

always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h03) crtc_not_impl_display_enable_skew <= io_writedata[6:5];

always @(posedge clk_sys) begin
	if     (crtc_io_write && ~crtc_protect && crtc_io_index == 6'h03) crtc_horizontal_blanking_end <= { crtc_horizontal_blanking_end[5], io_writedata[4:0] };
	else if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h05) crtc_horizontal_blanking_end <= { io_writedata[7], crtc_horizontal_blanking_end[4:0] };
end

always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h04) crtc_horizontal_retrace_start[7:0] <= io_writedata[7:0];
always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h05) crtc_horizontal_retrace_skew <= io_writedata[6:5];
always @(posedge clk_sys) if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h05) crtc_horizontal_retrace_end  <= io_writedata[4:0];

always @(posedge clk_sys) begin
	if     (crtc_io_write && ~crtc_protect && crtc_io_index == 6'h06) crtc_vertical_total[7:0] <= io_writedata[7:0];
	else if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h07) crtc_vertical_total[9:8] <= { io_writedata[5], io_writedata[0] };
end

always @(posedge clk_sys) begin
	if     (crtc_io_write                  && crtc_io_index == 6'h10) crtc_vertical_retrace_start[7:0] <= io_writedata[7:0];
	else if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h07) crtc_vertical_retrace_start[9:8] <= { io_writedata[7], io_writedata[2] };
end

always @(posedge clk_sys) begin
	if     (crtc_io_write                  && crtc_io_index == 6'h12) crtc_vertical_display_size[7:0] <= io_writedata[7:0];
	else if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h07) crtc_vertical_display_size[9:8] <= { io_writedata[6], io_writedata[1]};
end

always @(posedge clk_sys) begin
	if     (crtc_io_write && crtc_io_index == 6'h18) crtc_line_compare[7:0] <= io_writedata[7:0];
	else if(crtc_io_write && crtc_io_index == 6'h07) crtc_line_compare[8]   <= io_writedata[4];
	else if(crtc_io_write && crtc_io_index == 6'h09) crtc_line_compare[9]   <= io_writedata[6];
end

always @(posedge clk_sys) begin
	if     (crtc_io_write                  && crtc_io_index == 6'h15) crtc_vertical_blanking_start[7:0] <= io_writedata[7:0];
	else if(crtc_io_write && ~crtc_protect && crtc_io_index == 6'h07) crtc_vertical_blanking_start[8]   <= io_writedata[3];
	else if(crtc_io_write                  && crtc_io_index == 6'h09) crtc_vertical_blanking_start[9]   <= io_writedata[5];
end

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h08) crtc_address_byte_panning <= io_writedata[6:5];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h08) crtc_row_preset           <= io_writedata[4:0];

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h09) crtc_vertical_doublescan  <= io_writedata[7];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h09) crtc_row_max              <= io_writedata[4:0];

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h0A) crtc_cursor_off           <= io_writedata[5];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h0A) crtc_cursor_row_start     <= io_writedata[4:0];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h0B) crtc_cursor_skew          <= io_writedata[6:5];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h0B) crtc_cursor_row_end       <= io_writedata[4:0];

always @(posedge clk_sys) begin
	if     (crtc_io_write && crtc_io_index == 6'h0C) crtc_address_start[15:8] <= io_writedata[7:0];
	else if(crtc_io_write && crtc_io_index == 6'h0D) crtc_address_start[7:0]  <= io_writedata[7:0];
end

always @(posedge clk_sys) begin
	if     (crtc_io_write && crtc_io_index == 6'h0E) crtc_address_cursor[15:8] <= io_writedata[7:0];
	else if(crtc_io_write && crtc_io_index == 6'h0F) crtc_address_cursor[7:0]  <= io_writedata[7:0];
end

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h11) crtc_protect                   <= io_writedata[7];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h11) crtc_not_impl_5_refresh_cycles <= io_writedata[6];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h11) crtc_enable_vert_int           <= io_writedata[5];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h11) crtc_clear_vert_int            <= io_writedata[4];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h11) crtc_vertical_retrace_end      <= io_writedata[3:0];

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h13) crtc_address_offset[7:0]       <= io_writedata[7:0];

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h14) crtc_address_doubleword        <= io_writedata[6];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h14) crtc_not_impl_address_clk_div_4<= io_writedata[5];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h14) crtc_row_underline             <= io_writedata[4:0];

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h16) crtc_vertical_blanking_end <= io_writedata[7:0];

always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_timing_enable                <= io_writedata[7];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_address_byte                 <= io_writedata[6];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_address_bit0                 <= io_writedata[5];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_not_impl_address_clk_div_2   <= io_writedata[3];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_not_impl_scan_line_clk_div_2 <= io_writedata[2];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_address_bit14                <= io_writedata[1];
always @(posedge clk_sys) if(crtc_io_write && crtc_io_index == 6'h17) crtc_address_bit13                <= io_writedata[0];

//------------------------------------------------------------------------------ crtc data write (extended)

reg [7:0] crtc_reg31, crtc_reg32, crtc_reg33, crtc_reg34, crtc_reg35, crtc_reg36, crtc_reg37, crtc_reg3f;

always @(posedge clk_sys) if(~rst_n) crtc_reg31 <= 0; else if(crtc_io_write && crtc_io_index == 6'h31) crtc_reg31 <= io_writedata;
always @(posedge clk_sys) if(~rst_n) crtc_reg32 <= 0; else if(crtc_io_write && crtc_io_index == 6'h32) crtc_reg32 <= io_writedata;
always @(posedge clk_sys) if(~rst_n) crtc_reg33 <= 0; else if(crtc_io_write && crtc_io_index == 6'h33) crtc_reg33 <= io_writedata;
always @(posedge clk_sys) if(~rst_n) crtc_reg34 <= 0; else if(crtc_io_write && crtc_io_index == 6'h34) crtc_reg34 <= io_writedata;
always @(posedge clk_sys) if(~rst_n) crtc_reg35 <= 0; else if(crtc_io_write && crtc_io_index == 6'h35) crtc_reg35 <= ~crtc_protect ? io_writedata : {io_writedata[7], crtc_reg35[6:5], io_writedata[4], crtc_reg35[3:0]};
always @(posedge clk_sys) if(~rst_n) crtc_reg36 <= 0; else if(crtc_io_write && crtc_io_index == 6'h36) crtc_reg36 <= io_writedata;
always @(posedge clk_sys) if(~rst_n) crtc_reg37 <= 0; else if(crtc_io_write && crtc_io_index == 6'h37) crtc_reg37 <= io_writedata;
always @(posedge clk_sys) if(~rst_n) crtc_reg3f <= 0; else if(crtc_io_write && crtc_io_index == 6'h3f) crtc_reg3f <= io_writedata;

always @(posedge clk_sys) begin
	if(~rst_n) begin
		crtc_address_start[19:16]  <= 0;
		crtc_address_cursor[19:16] <= 0;
	end
	else if(crtc_io_write && crtc_io_index == 6'h33) begin
		crtc_address_start[19:16]  <= io_writedata[3:0];
		crtc_address_cursor[19:16] <= io_writedata[7:4];
	end
end

always @(posedge clk_sys) begin
	if(~rst_n) begin
		crtc_vertical_blanking_start[10] <= 0;
		crtc_vertical_total[10]          <= 0;
		crtc_vertical_display_size[10]   <= 0;
		crtc_vertical_retrace_start[10]  <= 0;
		crtc_line_compare[10]            <= 0;
	end
	else if(crtc_io_write && crtc_io_index == 6'h35) begin
		if (~crtc_protect) begin
			crtc_vertical_blanking_start[10] <= io_writedata[0];
			crtc_vertical_total[10]          <= io_writedata[1];
			crtc_vertical_display_size[10]   <= io_writedata[2];
			crtc_vertical_retrace_start[10]  <= io_writedata[3];
		end
		crtc_line_compare[10]                <= io_writedata[4];
	end
end

always @(posedge clk_sys) begin
	if(~rst_n) begin
		crtc_horizontal_total[8]          <= 0;
		crtc_horizontal_blanking_start[8] <= 0;
		crtc_horizontal_retrace_start[8]  <= 0;
		crtc_address_offset[8]            <= 0;
	end
	else if(crtc_io_write && crtc_io_index == 6'h3f) begin
		crtc_horizontal_total[8]          <= io_writedata[0];
		crtc_horizontal_blanking_start[8] <= io_writedata[2];
		crtc_horizontal_retrace_start[8]  <= io_writedata[4];
		crtc_address_offset[8]            <= io_writedata[7];
	end
end

//------------------------------------------------------------------------------ crtc data read

reg  [7:0] host_io_read_crtc;
always @(*) begin
	case(crtc_io_index)
		6'h00: host_io_read_crtc = crtc_horizontal_total[7:0];
		6'h01: host_io_read_crtc = crtc_horizontal_display_size;
		6'h02: host_io_read_crtc = crtc_horizontal_blanking_start[7:0];
		6'h03: host_io_read_crtc = { 1'b1, crtc_not_impl_display_enable_skew, crtc_horizontal_blanking_end[4:0] };
		6'h04: host_io_read_crtc = crtc_horizontal_retrace_start[7:0];
		6'h05: host_io_read_crtc = { crtc_horizontal_blanking_end[5], crtc_horizontal_retrace_skew, crtc_horizontal_retrace_end };
		6'h06: host_io_read_crtc = crtc_vertical_total[7:0];
		6'h07: host_io_read_crtc = { crtc_vertical_retrace_start[9], crtc_vertical_display_size[9], crtc_vertical_total[9], crtc_line_compare[8], crtc_vertical_blanking_start[8],
		                             crtc_vertical_retrace_start[8], crtc_vertical_display_size[8], crtc_vertical_total[8] };
		6'h08: host_io_read_crtc = { 1'b0, crtc_address_byte_panning, crtc_row_preset };
		6'h09: host_io_read_crtc = { crtc_vertical_doublescan, crtc_line_compare[9], crtc_vertical_blanking_start[9], crtc_row_max };
		6'h0A: host_io_read_crtc = { 2'b0, crtc_cursor_off, crtc_cursor_row_start };
		6'h0B: host_io_read_crtc = { 1'b0, crtc_cursor_skew, crtc_cursor_row_end };
		6'h0C: host_io_read_crtc = crtc_address_start[15:8];
		6'h0D: host_io_read_crtc = crtc_address_start[7:0];
		6'h0E: host_io_read_crtc = crtc_address_cursor[15:8];
		6'h0F: host_io_read_crtc = crtc_address_cursor[7:0];
		6'h10: host_io_read_crtc = crtc_vertical_retrace_start[7:0];
		6'h11: host_io_read_crtc = { crtc_protect, crtc_not_impl_5_refresh_cycles, crtc_enable_vert_int, crtc_clear_vert_int, crtc_vertical_retrace_end };
		6'h12: host_io_read_crtc = crtc_vertical_display_size[7:0];
		6'h13: host_io_read_crtc = crtc_address_offset[7:0];
		6'h14: host_io_read_crtc = { 1'b0, crtc_address_doubleword, crtc_not_impl_address_clk_div_4, crtc_row_underline };
		6'h15: host_io_read_crtc = crtc_vertical_blanking_start[7:0];
		6'h16: host_io_read_crtc = crtc_vertical_blanking_end;
		6'h17: host_io_read_crtc = { crtc_timing_enable, crtc_address_byte, crtc_address_bit0, 1'b0, crtc_not_impl_address_clk_div_2, crtc_not_impl_scan_line_clk_div_2, crtc_address_bit14, crtc_address_bit13 };
		6'h18: host_io_read_crtc = crtc_line_compare[7:0];
		6'h31: host_io_read_crtc = crtc_reg31;
		6'h32: host_io_read_crtc = crtc_reg32;
		6'h33: host_io_read_crtc = crtc_reg33;
		6'h34: host_io_read_crtc = crtc_reg34;
		6'h35: host_io_read_crtc = crtc_reg35;
		6'h36: host_io_read_crtc = crtc_reg36;
		6'h37: host_io_read_crtc = crtc_reg37;
		6'h3f: host_io_read_crtc = crtc_reg3f;
		default: host_io_read_crtc = 0;
	endcase
end

//------------------------------------------------------------------------------ interrupt

wire dot_memory_load_vertical_blank_start;

reg interrupt = 0;
always @(posedge clk_sys) begin
	reg old_r1, old_r2;
	if(~rst_n) interrupt <=0;
	else begin
		old_r1 <= dot_memory_load_vertical_blank_start;
		old_r2 <= old_r1;
		if(~crtc_enable_vert_int) begin
			if(~old_r2 & old_r1) interrupt <=1;
			if(~crtc_clear_vert_int) interrupt <=0;
		end
		else begin
			interrupt <=0;
		end
	end
end

assign irq = interrupt;

//------------------------------------------------------------------------------ vga_rst_n

// Two flip-flop synchronizer: (clk_sys, rst_n) --(CDC)--> (clk_vga, vga_rst_n)
reg vga_rst_n_reg;
reg [1:0] rst_n_xfer_pipe;
always @(posedge clk_vga) { vga_rst_n_reg, rst_n_xfer_pipe } <= { rst_n_xfer_pipe, rst_n };
wire vga_rst_n = vga_rst_n_reg;

//------------------------------------------------------------------------------ clk

reg [27:0] clk_rate;
always @(posedge clk_vga) clk_rate <= clock_rate_vga;

reg ce_frac;                 // the fractional divider's enable (the fallback)
wire ce_dot;                 // the dot-clock PLL's enable (dotclk_ce)
wire ce_video;
reg [27:0] pixclk;
reg [27:0] ce_video_sum;
// The dot clock is a fractional divider of clk_vga, so a few pixels per line are
// one clk_vga cycle longer than the rest. Left free-running, the position of
// those long pixels drifts from line to line (28.322 MHz on an 85 MHz clock: one
// long pixel per ~833 dots, walking ~67 dots per line), which the analog output
// shows as a slow horizontal wobble. Restarting the accumulator at every hsync
// gives every line the identical cycle pattern instead. Only done when the
// 60 Hz retiming is off, since that mode tunes the average rate per frame.
reg hs_line_lock;
always @(posedge clk_vga) begin
	if(~vga_rst_n) begin
		ce_video_sum <= 28'd0;
		ce_frac <= 1'b0;
		hs_line_lock <= 1'b0;
	end
	else begin
		ce_frac <= 1'b0;
		hs_line_lock <= vga_horiz_sync;
		// Reset on the sync start edge only (active level = ~general_hsync): with the
		// two-character sync delay the sync end can fall inside the visible line.
		if(~vga_f60 && (vga_horiz_sync ^ hs_line_lock) && (vga_horiz_sync == ~general_hsync)) begin
			ce_video_sum <= 28'd0;
		end
		else if(ce_video_sum + pixclk >= clk_rate) begin
			ce_video_sum <= ce_video_sum + pixclk - clk_rate;
			ce_frac <= 1'b1;
		end
		else begin
			ce_video_sum <= ce_video_sum + pixclk;
		end
	end
end

wire [4:0] clock_select = {crtc_reg31[7:6],crtc_reg34[1],general_clock_select};
reg [27:0] pixclk_orig;
// Native 24bpp: the BIOS mode counts one byte per dot (1920 dots per 640-pixel
// line, 298-character total) on the 36 MHz clock, a 15 kHz line rate. A real card
// feeds the DAC a tripled clock; run the dot clock so the line rate is the
// standard 31.469 kHz (about 75 MHz, frame 59.9 Hz): dots per line x 31469.
wire [27:0] pixclk_n24 = {crtc_horizontal_total + 9'd5, 3'b000} * 28'd31469;
reg [31:0] pixcnt;
reg [31:0] pix60;
reg        old_sync;
// ET4000 clock select {CRTC 34h[1], MISC[3:2]}: the BIOS uses 0 (25.175) and 1 (28.322)
// for the VGA modes, 4 for 800x600 and the 132-column text modes, and 2 for 1024x768.
// The clock chip is board-specific; a board that runs 1024x768 non-interlaced at 60 Hz
// has 65 MHz at index 2 (1328 dots x 806 lines x 60 Hz = 64.2 MHz). The legacy raster
// cannot run that fast on the 85 MHz system clock, so the 65 MHz entry applies to the
// framebuffer modes only (8/16bpp 1024x768: 105h, 116h, 117h), where the line fetcher
// delivers the pixels; the planar 16-colour modes keep 32.5 MHz. Index 4 is 40 MHz, as
// on ET4000 boards with 36 MHz at index 3 and 40 at index 4: the BIOS's 800x600 tables
// are VESA's 800x600@60 totals (1056 x 628, 60.3 Hz at 40 MHz; 54.1 Hz at 36 MHz), and
// its 132-column modes (1288 dots) run at 31.1 kHz on 40 MHz, below 28 kHz on 36 MHz.
always @(posedge clk_vga) begin
	case(clock_select[3:0])
		0 : pixclk_orig <= 28'd25175000;
		1 : pixclk_orig <= 28'd28322000;
		2 : pixclk_orig <= fb_native ? 28'd65000000 : 28'd32514000;
		4 : pixclk_orig <= 28'd40000000;
		default : pixclk_orig <= 28'd35900000;
	endcase
end

always @(posedge clk_vga) begin
	if(~vga_rst_n || ~vga_f60) begin
		pixclk <= fb_native24 ? ((clk_rate<pixclk_n24) ? clk_rate : pixclk_n24) : (clk_rate<pixclk_orig) ? clk_rate : pixclk_orig;
		pixcnt <= 32'd0;
		pix60 <= 32'd0;
		old_sync <= 1'b0;
	end
	else if(ce_video) begin
		old_sync <= vga_vert_sync;
		pixcnt <= pixcnt + 32'd1;
		if(~old_sync & vga_vert_sync) begin
			pix60 <= {pixcnt[26:0],5'd0}+{pixcnt[27:0],4'd0}+{pixcnt[28:0],3'd0}+{pixcnt[29:0],2'd0};
			pixcnt <= 32'd0;
		end
		
		if(pix60<32'd15000000) pixclk <= 28'd15000000;
		else if(pix60>clk_rate) pixclk <= clk_rate;
		else pixclk <= pix60[27:0];
	end
end

// Dot-clock PLL. When the top level reports the PLL locked and settled on the rate
// this mode wants (dotclk_valid), the pixel enable follows the PLL's edges through
// dotclk_ce instead of the fractional divider: the dot count per line is then exact
// and tied to a real clock. The divider stays as the fallback while the PLL
// reprograms, and for 24bpp geometries other than the one the table rate was made
// for (2384 dots x 31469 Hz).
reg [1:0] dotclk_valid_s = 2'b00;    // CLK_50M -> clk_vga
always @(posedge clk_vga) dotclk_valid_s <= {dotclk_valid_s[0], dotclk_valid};
wire fb24_rate_ok = (pixclk_n24 > 28'd74_900_000) && (pixclk_n24 < 28'd75_150_000);
wire dot_slaved = dotclk_valid_s[1] && (~fb_native24 || fb24_rate_ok) && ~vga_f60;
dotclk_ce dotclk_ce_inst (.clk(clk_vga), .dotclk(dotclk), .valid(dot_slaved), .ce(ce_dot));
assign ce_video = dot_slaved ? ce_dot : ce_frac;
assign vga_dot_slaved = dot_slaved;
always @(posedge clk_vga) begin
	vga_dot_rate <= fb_native24 ? 3'd5 :
	                (clock_select[3:0] == 4'd0) ? 3'd0 :
	                (clock_select[3:0] == 4'd1) ? 3'd1 :
	                (clock_select[3:0] == 4'd2) ? (fb_native ? 3'd4 : 3'd2) :
	                (clock_select[3:0] == 4'd4) ? 3'd6 : 3'd3;
end

//------------------------------------------------------------------------------ graphics controller (extended) segment select

reg [5:0] seg_rd, seg_wr;
always @(posedge clk_sys) begin
	if(~rst_n) {seg_rd, seg_wr} <= 0;
	else if(io_c_write && io_address == 'hD) {seg_rd[3:0], seg_wr[3:0]} <= io_writedata;
	// Port 3CB holds segment bits 5:4 (ET4000/W32 register). The BIOS reports 2 MB of
	// video memory (from CRTC 37h), so bit 4 of each segment is needed to reach the
	// second megabyte; bit 5 is not implemented and reads as 0. A chip detector writes
	// 33h here and reads it back to tell a W32 from an ET4000AX: it gets 11h, so the
	// card still identifies as the AX (see the read mux). Reads must return the
	// implemented bits: the VGA BIOS read-modify-writes this port on mode set and in
	// its window-set function, and a fixed FF or 00 there corrupted the other window.
	else if(io_c_write && io_address == 'hB) {seg_rd[5:4], seg_wr[5:4]} <= {1'b0, io_writedata[4], 1'b0, io_writedata[0]};
end

//------------------------------------------------------------------------------ graphics controller io

reg [3:0] graph_io_index;
always @(posedge clk_sys) if(~rst_n) graph_io_index <= 4'd0; else if(io_c_write && io_address == 4'hE) graph_io_index <= io_writedata[3:0];

wire graph_io_write = io_c_write && io_address == 4'hF;

//------------------------------------------------------------------------------ graphics controller data

reg [3:0] graph_color_compare_map;
reg [3:0] graph_color_compare_dont_care;

reg [3:0] graph_write_set_map;
reg [3:0] graph_write_enable_map;
reg [1:0] graph_write_function;
reg [2:0] graph_write_rotate;
reg [7:0] graph_write_mask;
reg [1:0] graph_write_mode;

reg [1:0] graph_read_map_select;
reg       graph_read_mode;

reg [1:0] graph_shift_mode;

reg [1:0] graph_system_memory; // selects which 128 KB region of the 0xA0000-0xBFFFF area the VGA graphics memory is mapped into

//not implemented graphic regs:
reg       graph_not_impl_chain_odd_even;
reg       graph_not_impl_host_odd_even;
reg       graph_not_impl_graphic_mode;

//------------------------------------------------------------------------------ graphics controller data write

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd0) graph_write_set_map           <= io_writedata[3:0];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd1) graph_write_enable_map        <= io_writedata[3:0];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd2) graph_color_compare_map       <= io_writedata[3:0];

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd3) graph_write_function          <= io_writedata[4:3];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd3) graph_write_rotate            <= io_writedata[2:0];

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd4) graph_read_map_select         <= io_writedata[1:0];

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd5) graph_shift_mode              <= io_writedata[6:5];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd5) graph_not_impl_host_odd_even  <= io_writedata[4];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd5) graph_read_mode               <= io_writedata[3];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd5) graph_write_mode              <= io_writedata[1:0];

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd6) graph_system_memory           <= io_writedata[3:2];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd6) graph_not_impl_chain_odd_even <= io_writedata[1];
always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd6) graph_not_impl_graphic_mode   <= io_writedata[0];

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd7) graph_color_compare_dont_care <= io_writedata[3:0];

always @(posedge clk_sys) if(graph_io_write && graph_io_index == 4'd8) graph_write_mask              <= io_writedata[7:0];

//------------------------------------------------------------------------------ graphics controller data read

reg [7:0] host_io_read_graph;

always @(*) begin
	case(graph_io_index)
		0: host_io_read_graph = { 4'b0, graph_write_set_map };
		1: host_io_read_graph = { 4'b0, graph_write_enable_map };
		2: host_io_read_graph = { 4'b0, graph_color_compare_map };
		3: host_io_read_graph = { 3'b0, graph_write_function, graph_write_rotate };
		4: host_io_read_graph = { 6'd0, graph_read_map_select };
		5: host_io_read_graph = { 1'b0, graph_shift_mode, graph_not_impl_host_odd_even, graph_read_mode, 1'b0, graph_write_mode };
		6: host_io_read_graph = { 4'd0, graph_system_memory, graph_not_impl_chain_odd_even, graph_not_impl_graphic_mode };
		7: host_io_read_graph = { 4'd0, graph_color_compare_dont_care };
		8: host_io_read_graph = graph_write_mask;
		default: host_io_read_graph = 0;
	endcase
end

//------------------------------------------------------------------------------ attribute controller io

reg attrib_flip_flop;
always @(posedge clk_sys) begin
	if(~rst_n)                                                                              attrib_flip_flop <= 1'b0;
	else if((io_b_read_valid || io_d_read_valid) && ~host_io_ignored && io_address == 4'hA) attrib_flip_flop <= 1'b0;
	else if(io_c_write && io_address == 4'h0)                                               attrib_flip_flop <= ~attrib_flip_flop;
end

// Attribute Controller Palette Address Source (PAS) changes internal palette RAM access.
// 0 = enables CPU write access to palette RAM (Attribute Controller cannot access palette RAM)
// 1 = disables CPU write access to palette RAM (Attribute Controller can access to palette RAM)
// Note: Some video cards always allow Attribute Controller access to palette RAM?
reg attrib_pas;
always @(posedge clk_sys) if(~rst_n) attrib_pas <= 1'd0; else if(io_c_write && io_address == 4'h0 && ~(attrib_flip_flop)) attrib_pas <= io_writedata[5];
reg [4:0] attrib_io_index;
always @(posedge clk_sys) if(~rst_n) attrib_io_index <= 5'd0; else if(io_c_write && io_address == 4'h0 && ~(attrib_flip_flop)) attrib_io_index <= io_writedata[4:0];

wire attrib_io_write = io_c_write && io_address == 4'h0 && attrib_flip_flop;

//------------------------------------------------------------------------------ attribute controller data

reg       attrib_pelclock_div2;

reg       attrib_color_bit5_4_enable;
reg [1:0] attrib_color_bit7_6_value;
reg [1:0] attrib_color_bit5_4_value;

reg       attrib_panning_after_compare_match;

reg [3:0] attrib_panning_value;

reg       attrib_blinking;

reg       attrib_9bit_same_as_8bit;

// Sets the txt attribute byte interpretation used in text modes:
// 0 = txt color attribute (e.g. CGA, EGA, VGA)
// 1 = txt monochrome attribute (e.g. MDA/Hercules Emulation)
reg       attrib_mono_emulation;

reg       attrib_graphic_mode;

reg [7:0] attrib_color_overscan;

reg [3:0] attrib_mask;

//------------------------------------------------------------------------------ attribute controller data write

always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_color_bit5_4_enable         <= io_writedata[7];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_pelclock_div2               <= io_writedata[6];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_panning_after_compare_match <= io_writedata[5];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_blinking                    <= io_writedata[3];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_9bit_same_as_8bit           <= io_writedata[2];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_mono_emulation              <= io_writedata[1];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h10) attrib_graphic_mode                <= io_writedata[0];

always @(posedge clk_sys) if(~rst_n) attrib_color_overscan <= 8'd0; else if(attrib_io_write && attrib_io_index == 5'h11) attrib_color_overscan <= io_writedata[7:0];

always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h12) attrib_mask <= io_writedata[3:0];

always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h13) attrib_panning_value <= io_writedata[3:0];

always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h14) attrib_color_bit7_6_value <= io_writedata[3:2];
always @(posedge clk_sys) if(attrib_io_write && attrib_io_index == 5'h14) attrib_color_bit5_4_value <= io_writedata[1:0];

// ------------------------------------------------------------------------------ attribute controller data write (extended)

reg [7:0] attrib_reg16, attrib_reg17;

always @(posedge clk_sys) if(~rst_n) attrib_reg16 <= 8'd0; else if(attrib_io_write && attrib_io_index == 5'h16) attrib_reg16 <= io_writedata[7:0]; // Miscellaneous
always @(posedge clk_sys) if(~rst_n) attrib_reg17 <= 8'd0; else if(attrib_io_write && attrib_io_index == 5'h17) attrib_reg17 <= io_writedata[7:0]; // Miscellaneous 1

//------------------------------------------------------------------------------ attribute controller data read

wire [7:0] host_io_read_attrib =
	(attrib_io_index == 5'h10)?     { attrib_color_bit5_4_enable, attrib_pelclock_div2, attrib_panning_after_compare_match, 1'b0,
	                                  attrib_blinking, attrib_9bit_same_as_8bit, attrib_mono_emulation, attrib_graphic_mode } :
	(attrib_io_index == 5'h11)?     attrib_color_overscan :
	(attrib_io_index == 5'h12)?     { 4'd0, attrib_mask } :
	(attrib_io_index == 5'h13)?     { 4'd0, attrib_panning_value } :
	(attrib_io_index == 5'h14)?     { 4'd0, attrib_color_bit7_6_value, attrib_color_bit5_4_value } :
	(attrib_io_index == 5'h16)?     attrib_reg16 :
	(attrib_io_index == 5'h17)?     attrib_reg17 :
	                                8'h00;

//------------------------------------------------------------------------------ dac

// HiColor RAMDAC, modelled on the part the Tseng BIOS probes for: by its protocol (index and data through
// 3C6h, pixel mode in indexed register 3) one of SGS-Thomson's STG1700 family. This comment named a Sierra
// SC15025 until release 17; that part reaches its extended registers through 3C7h and 3C8h.
// Four reads of the pel mask (3C6h) in a row unlock the hidden command register:
// the following 3C6h accesses hit it instead of the mask, until any access to
// 3C7h-3C9h resets the count. A command written with bit 4 set opens the
// extended-register protocol on 3C6h: the next writes are the index, a zero,
// then the data (further bytes are plain command writes again). The BIOS's DAC
// probe (7A6Bh) reads extended register 1 this way and takes a non-zero value as
// "this DAC is present"; its mode set then writes extended register 3 = 02h for the
// 15bpp modes, 03h for 16bpp and 05h for 24bpp, and finally the command 08h.
// A command with bit 7 set is the AT&T 20C490 way instead (bits 7:5 = 100 15bpp,
// 110 16bpp, 111 24bpp). Both roads end in vga_dac_565 (1 = 5:6:5), which selects
// the framebuffer format as on a real card, instead of an OSD option.
reg [7:0] dac_mask;
reg [2:0] hidac_cnt;      // 3C6h reads since the last 3C7h-3C9h access, saturating at 4
reg [7:0] hidac_cmd;
reg       hidac_armed;    // command written with bit 4: index, zero, data follow
reg [1:0] hidac_phase;
reg [7:0] hidac_idx, hidac_ext3;
wire      hidac_unlocked = (hidac_cnt == 3'd4);
wire      hidac_data_rd  = hidac_unlocked && hidac_armed && (hidac_phase == 2'd2);
wire      dac_io = (io_c_read_valid || io_c_write) && (io_address == 4'h7 || io_address == 4'h8 || io_address == 4'h9);
wire [7:0] hidac_ext_rd = (hidac_idx == 8'h01) ? 8'h01 :        // extended register 1: "the DAC is here"
                          (hidac_idx == 8'h03) ? hidac_ext3 : 8'h00;
always @(posedge clk_sys) begin
	if(~rst_n) begin
		dac_mask <= 8'hFF; hidac_cnt <= 3'd0; hidac_cmd <= 8'h00; hidac_armed <= 1'b0; hidac_phase <= 2'd0;
		hidac_idx <= 8'h00; hidac_ext3 <= 8'h00;
	end
	else begin
		if(dac_io) begin
			hidac_cnt <= 3'd0; hidac_phase <= 2'd0;
		end
		else if(io_c_read_valid && io_address == 4'h6) begin
			if(~hidac_unlocked)    hidac_cnt <= hidac_cnt + 3'd1;
			else if(hidac_data_rd) begin hidac_armed <= 1'b0; hidac_phase <= 2'd0; end
		end
		if(io_c_write && io_address == 4'h6) begin
			if(~hidac_unlocked) dac_mask <= io_writedata[7:0];
			else if(~hidac_armed) begin
				hidac_cmd   <= io_writedata[7:0];
				hidac_armed <= io_writedata[4];
				hidac_phase <= 2'd0;
			end
			else case(hidac_phase)
				2'd0: begin hidac_idx <= io_writedata[7:0]; hidac_phase <= 2'd1; end
				2'd1: hidac_phase <= 2'd2;
				default: begin
					if(hidac_idx == 8'h03) hidac_ext3 <= io_writedata[7:0];
					hidac_armed <= 1'b0; hidac_phase <= 2'd0;
				end
			endcase
		end
	end
end
assign vga_dac_565 = hidac_cmd[7] ? hidac_cmd[6] : (hidac_ext3 == 8'h03);

reg       dac_is_read;
always @(posedge clk_sys) begin
	if(~rst_n)                                dac_is_read <= 1'd0;
	else if(io_c_write && io_address == 4'h7) dac_is_read <= 1'b1;
	else if(io_c_write && io_address == 4'h8) dac_is_read <= 1'b0;
end

reg [1:0] dac_cnt;
always @(posedge clk_sys) begin
	if(~rst_n)                                                                        dac_cnt <= 2'd0;
	else if(io_c_write && io_address == 4'h7)                                         dac_cnt <= 2'd0;
	else if(io_c_write && io_address == 4'h8)                                         dac_cnt <= 2'd0;
	else if((io_c_read_valid || io_c_write) && io_address == 4'h9 && dac_cnt == 2'd2) dac_cnt <= 2'd0;
	else if((io_c_read_valid || io_c_write) && io_address == 4'h9)                    dac_cnt <= dac_cnt + 2'd1;
end

reg [7:0] dac_read_index;
always @(posedge clk_sys) begin
	if(~rst_n)                                                            dac_read_index <= 8'd0;
	else if(io_c_write && io_address == 4'h7)                             dac_read_index <= io_writedata[7:0];
	else if(io_c_read_valid  && io_address == 4'h9 && dac_cnt == 2'd2)    dac_read_index <= dac_read_index + 8'd1;
end

reg [7:0] dac_write_index;
always @(posedge clk_sys) begin
	if(~rst_n)                                                    dac_write_index <= 8'd0;
	else if(io_c_write && io_address == 4'h8)                     dac_write_index <= io_writedata[7:0];
	else if(io_c_write && io_address == 4'h9 && dac_cnt == 2'd2)  dac_write_index <= dac_write_index + 8'd1;
end

reg [11:0] dac_write_buffer;
always @(posedge clk_sys) begin
	if(~rst_n)                                dac_write_buffer <= 12'd0;
	else if(io_c_write && io_address == 4'h9) dac_write_buffer <= { dac_write_buffer[5:0], io_writedata[5:0] };
end

reg [7:0] dac_reg9;
always @(posedge clk_sys) begin
	if(~rst_n)                                 dac_reg9 <= 8'd0;
	else if(io_c_write && io_address == 4'h9)  dac_reg9 <= io_writedata;
end

//------------------------------------------------------------------------------ host io read

wire host_io_vertical_retrace;
wire host_io_not_displaying;

wire [7:0] host_io_read_wire = 
	(host_io_ignored)                                            ? 8'hFF :
	(io_c_read_valid && io_address == 4'hC)                      ? { general_vsync, general_hsync, general_odd_even_page, 1'b0, general_clock_select, general_enable_ram, general_io_space } : //misc output reg
	(io_c_read_valid && io_address == 4'h2)                      ? { interrupt, 2'b0, 1'b1, 4'b0 } : //input status 0
	// bit1: live toggling signal (mirrors display-enable).  The Bochs VBIOS's
	// 3-phase toggle detector (c000:630B) polls IS1 bit1; with bit1 wired zero
	// its timeout costs ~+18M sim of boot.  Real-era software never reads bit1
	// (EGA light-pen strobe).  ao486's vga.v has the same zero-wired bit.
	((io_b_read_valid || io_d_read_valid) && io_address == 4'hA) ? { ~host_io_vertical_retrace, 3'b0, host_io_vertical_retrace, 1'b0, host_io_not_displaying, host_io_not_displaying } : //input status 1
	((io_b_read_valid || io_d_read_valid) && io_address == 4'h8) ? { dmc_bit_7_key, herc_2nd_page_enabled, dmc_bit_5_key, 5'b00000} : // display mode control
	(io_c_read_valid && io_address == 4'h0)                      ? { 2'b0, attrib_pas, attrib_io_index } : //attrib read index (regardless the flip-flop state)
	(io_c_read_valid && io_address == 4'h1)                      ? host_io_read_attrib : //attrib read data
	(io_c_read_valid && io_address == 4'h4)                      ? { 5'd0, seq_io_index } : //seq index
	(io_c_read_valid && io_address == 4'h5)                      ? host_io_read_seq : //seq data
	(io_c_read_valid && io_address == 4'h6)                      ? (hidac_data_rd ? hidac_ext_rd : hidac_unlocked ? hidac_cmd : dac_mask) : //pel mask / hidden command register / extended register
	(io_c_read_valid && io_address == 4'h7)                      ? { 6'd0, dac_is_read? 2'b11 : 2'b00 } : //dac state
	(io_c_read_valid && io_address == 4'h8)                      ? dac_write_index :
	(io_c_read_valid && io_address == 4'h9)                      ? dac_reg9 :
	// Port 3CB (bank bits 5:4): only bit 4 of each half is implemented (2 MB). Chip
	// detectors (SciTech UniVBE, svgalib, VGAKIT) write 33h to it and read it back to
	// tell W32 variants from the ET4000AX, then read the W32 revision at port 217B,
	// which this core does not have, and end up at a chip they cannot drive (SciTech
	// 5.3a: "ET6000, not supported"). Reading back 11h keeps the ET4000AX identity,
	// which is what the emulated register set actually is, while bank switching
	// above 1 MB works (VBE modes needing more than 1 MB, multi-page hi-colour).
	(io_c_read_valid && io_address == 4'hB)                      ? { 3'b000, seg_rd[4], 3'b000, seg_wr[4] } :
	(io_c_read_valid && io_address == 4'hD)                      ? { seg_rd[3:0], seg_wr[3:0] } :
	(io_c_read_valid && io_address == 4'hE)                      ? { 4'd0, graph_io_index } :
	(io_c_read_valid && io_address == 4'hF)                      ? host_io_read_graph :
	((io_b_read_valid || io_d_read_valid) && io_address == 4'h4) ? { 2'b0, crtc_io_index } :
	((io_b_read_valid || io_d_read_valid) && io_address == 4'h5) ? host_io_read_crtc :
	(io_b_read_valid || io_d_read_valid)                         ? 8'hFF :
	                                                               8'h00; // 6'h1A (Feature Control Register)

//------------------------------------------------------------------------------ mem addressing

wire [1:0] host_memory_out_of_bounds_mask = { |graph_system_memory, graph_system_memory[1] };

// graph_system_memory
// 0: A0000h for 128kb   ->   00000h <= mem_address[16:0] < 20000h
// 1: A0000h for  64kb   ->   00000h <= mem_address[16:0] < 10000h
// 2: B0000h for  32kb   ->   10000h <= mem_address[16:0] < 18000h
// 3: B8000h for  32kb   ->   18000h <= mem_address[16:0] < 20000h
wire host_memory_out_of_bounds = |((mem_address[16:15] ^ graph_system_memory) & host_memory_out_of_bounds_mask);

wire [16:0] host_address_reduced = { ~host_memory_out_of_bounds_mask & mem_address[16:15], mem_address[14:0] };

wire [15:0] host_address =
	(seq_access_chain4)             ? { host_address_reduced[15:2], host_write ? seg_wr[1:0] : seg_rd[1:0] } : // segment select allows bank switching (4 banks) when 4 x 64kb plane RAM is active (used by e.g. Alien Carnage)
	(~seq_access_odd_even_disabled) ? { host_address_reduced[15:1], ~general_odd_even_page } :                 // general_odd_even_page selects the 1=upper/0=lower 64kb page of memory when in odd/even mode
	                                  host_address_reduced[15:0];

assign vga_memmode = { general_enable_ram, graph_system_memory };

//------------------------------------------------------------------------------ mem read

wire [7:0] host_ram_q [3:0];

reg [7:0] host_ram_reg [3:0]; // latched data

reg host_read_out_of_bounds;
always @(posedge clk_sys) begin
	if(~rst_n)                                           host_read_out_of_bounds <= 1'b0;
	else if(mem_read_valid && host_memory_out_of_bounds) host_read_out_of_bounds <= 1'b1;
	else                                                 host_read_out_of_bounds <= 1'b0;
end

reg [16:0] host_address_reduced_last;
always @(posedge clk_sys) begin
	if(~rst_n)              host_address_reduced_last <= 17'd0;
	else if(mem_read_valid) host_address_reduced_last <= host_address_reduced;
end

reg host_read_last;
always @(posedge clk_sys) begin
	if(~rst_n)   host_read_last <= 1'd0;
	else         host_read_last <= mem_read_valid && ~(host_memory_out_of_bounds);
end

wire [1:0] host_read_chain4_plane = host_address_reduced_last[1:0]; // chain4: single plane selected by A1:A0

wire [1:0] host_read_mode0_plane =
	(~seq_access_odd_even_disabled) ? { graph_read_map_select[1], host_address_reduced_last[0] } : // (A0=0) even: planes 0,2; (A0=1) odd: planes 1,3
	                                  graph_read_map_select;                                       // read plane select register

wire [7:0] host_read_mode1_data;
genvar pixel_i;
generate
	for (pixel_i = 0; pixel_i < 8; pixel_i = pixel_i + 1) begin : gen_host_read_mode1_data
	assign host_read_mode1_data[pixel_i] = 4'b0000 == (
		({ host_ram_q[3][pixel_i],  host_ram_q[2][pixel_i], host_ram_q[1][pixel_i], host_ram_q[0][pixel_i] } ^ graph_color_compare_map) & graph_color_compare_dont_care
	);
	end
endgenerate

assign mem_readdata =
	host_read_out_of_bounds   ? 8'hFF :                              // read address is out of bounds
	seq_access_chain4         ? host_ram_q[host_read_chain4_plane] : // chain4 mode bypasses read mode logic
	(graph_read_mode == 1'd0) ? host_ram_q[host_read_mode0_plane] :  // read mode 0
	                            host_read_mode1_data;                // read mode 1

always @(posedge clk_sys) begin
	if(~rst_n) begin
		host_ram_reg[0] <= 8'h00;
		host_ram_reg[1] <= 8'h00;
		host_ram_reg[2] <= 8'h00;
		host_ram_reg[3] <= 8'h00;
	end else if(host_read_last) begin
		host_ram_reg[0] <= host_ram_q[0];
		host_ram_reg[1] <= host_ram_q[1];
		host_ram_reg[2] <= host_ram_q[2];
		host_ram_reg[3] <= host_ram_q[3];
	end
end

//------------------------------------------------------------------------------ mem write

wire [7:0] host_write_set [3:0]; // one byte per plane
wire [7:0] host_writedata [3:0]; // one byte per plane

// Rotate
wire [7:0] host_writedata_rotate = (mem_writedata << (8 - graph_write_rotate)) |
                                   (mem_writedata >> graph_write_rotate);

// Bit Mask for Write Mode 3
wire [7:0] host_write_mode_3_mask = host_writedata_rotate & graph_write_mask;

genvar plane_i;
generate
	for (plane_i = 0; plane_i < 4; plane_i = plane_i + 1) begin : gen_host_writedata
`ifdef AO486_VGA_ET4000_WRITE_MODE_2_SET_RESET_OVERRIDE
		// The ET4000 datasheet explicitly states that, in Write Mode 2, the set/reset operation
		// functions normally, overriding the write mode 2 bit for a given map when enabled.
		// Could this be an ET4000 documentation error or an ET4000 hardware deviation from standard VGA behavior?
		// This causes disappearing Japanese main menu text in the game Rusty.

		// Set/Reset for Write Mode 0, 2 (host_write_set is only used for write mode 0, 2)
		assign host_write_set[plane_i] = graph_write_enable_map[plane_i] ? {8{graph_write_set_map[plane_i]}} : // write mode 0, 2 with set/reset enable (also for write mode 2 according to the ET4000 datasheet)
		                                 graph_write_mode[1]             ? {8{mem_writedata[plane_i]}} :       // write mode 2
		                                                                   host_writedata_rotate;              // write mode 0
`else
		// Set/Reset for Write Mode 0, 2 (host_write_set is only used for write mode 0, 2)
		assign host_write_set[plane_i] = graph_write_mode[1]             ? {8{mem_writedata[plane_i]}} :       // write mode 2 ignores set/reset
		                                 graph_write_enable_map[plane_i] ? {8{graph_write_set_map[plane_i]}} : // write mode 0 with    set/reset enable
		                                                                   host_writedata_rotate;              // write mode 0 without set/reset enable
`endif
		assign host_writedata[plane_i] = mem_write_dword ? mem_writedata_dword[8*plane_i +: 8] :
			(~graph_write_mode[0]) ? ( // Write Mode 0, 2
				// Logical function (ALU) and Bit Mask combined
				// 0=Replace:                                                (input &  mask) | (latch & ~mask)
				// 1=AND:     ((input & latch) & mask) | (latch & ~mask) <=> (input | ~mask) & latch
				// 2=OR:      ((input | latch) & mask) | (latch & ~mask) <=> (input &  mask) | latch
				// 3=XOR:     ((input ^ latch) & mask) | (latch & ~mask) <=> (input &  mask) ^ latch
				(graph_write_function==2'd0) ? (host_write_set[plane_i] &  graph_write_mask) | (host_ram_reg[plane_i] & ~graph_write_mask) :
				(graph_write_function==2'd1) ? (host_write_set[plane_i] | ~graph_write_mask) & host_ram_reg[plane_i] :
				(graph_write_function==2'd2) ? (host_write_set[plane_i] &  graph_write_mask) | host_ram_reg[plane_i] :
			  /*(graph_write_function==2'd3)*/ (host_write_set[plane_i] &  graph_write_mask) ^ host_ram_reg[plane_i]
			) : (graph_write_mode==2'd3) ? ( // Write Mode 3
				// The set/reset value passes the same logical function as the data of write modes 0 and 2;
				// the rotated CPU data ANDed with the Bit Mask register stands in for the bit mask.
				(graph_write_function==2'd0) ? ({8{graph_write_set_map[plane_i]}} &  host_write_mode_3_mask) | (host_ram_reg[plane_i] & ~host_write_mode_3_mask) :
				(graph_write_function==2'd1) ? ({8{graph_write_set_map[plane_i]}} | ~host_write_mode_3_mask) & host_ram_reg[plane_i] :
				(graph_write_function==2'd2) ? ({8{graph_write_set_map[plane_i]}} &  host_write_mode_3_mask) | host_ram_reg[plane_i] :
			  /*(graph_write_function==2'd3)*/ ({8{graph_write_set_map[plane_i]}} &  host_write_mode_3_mask) ^ host_ram_reg[plane_i]
			) : /*(graph_write_mode==2'd1)*/ ( // Write Mode 1
				// Latch Copy
				host_ram_reg[plane_i]
			);
	end
endgenerate

wire host_write = (mem_write || mem_write_dword) && ~(host_memory_out_of_bounds);

// Write mode 0 with no rotate, no set/reset, the replace function and a full
// bit mask stores host data unchanged, so a chain-4 dword is its four bytes
// in planes 0-3 at the dword's plane address.
assign mem_dword_write_ok = seq_access_chain4 && (graph_write_mode == 2'd0) &&
                            (graph_write_rotate == 3'd0) && (graph_write_function == 2'd0) &&
                            (graph_write_enable_map == 4'd0) && (graph_write_mask == 8'hFF);

wire [3:0] host_write_plane_mask =
	(mem_write_dword)               ? seq_map_write_enable :                                          // chain4 dword: plane i takes byte i
	(seq_access_chain4)             ? seq_map_write_enable & (4'b0001 << host_address_reduced[1:0]) : // chain4: single plane selected by A1:A0
	(~seq_access_odd_even_disabled) ? seq_map_write_enable & (4'b0101 << host_address_reduced[0]) :   // (A0=0) even: planes 0,2; (A0=1) odd: planes 1,3
	                                  seq_map_write_enable;                                           // use map mask directly

//------------------------------------------------------------------------------ optional on-demand scanline control

reg scanline_busy;
reg scanline_armed;
reg scanline_seen_active;
wire render_ce = ONDEMAND_SCANOUT ? scanline_busy : ce_video;
wire scanline_request_accept = ONDEMAND_SCANOUT && scanline_req_valid &&
	~scanline_busy;

assign scanline_req_ready = ONDEMAND_SCANOUT && ~scanline_busy;

always @(posedge clk_vga) begin
	if(~vga_rst_n) begin
		scanline_busy <= 1'b0;
		scanline_armed <= 1'b0;
		scanline_seen_active <= 1'b0;
		scanline_done <= 1'b0;
	end
	else begin
		scanline_done <= 1'b0;
		if(scanline_request_accept) begin
			scanline_busy <= 1'b1;
			scanline_armed <= 1'b0;
			scanline_seen_active <= 1'b0;
		end
		else if(ONDEMAND_SCANOUT && scanline_busy) begin
			// Do not accept a stale active level left by the preceding row.
			if(horiz_cnt == 0) scanline_armed <= 1'b1;
			if(scanline_armed && vga_ce && vga_blank_n)
				scanline_seen_active <= 1'b1;
			if(scanline_seen_active && vga_ce && ~vga_blank_n) begin
				scanline_busy <= 1'b0;
				scanline_done <= 1'b1;
			end
		end
	end
end

//------------------------------------------------------------------------------ memory address (graph)

wire dot_memory_load_active;
wire dot_memory_load;
wire dot_memory_load_first_in_frame;
wire dot_memory_load_first_in_line_matched;
wire dot_memory_load_first_in_line;
wire dot_memory_load_vertical_retrace_start;
wire dot_memory_load_vertical_retrace_end;

// memory load pipeline stages
reg memory_load_step_pre_first;
reg memory_load_step_pre;
reg memory_load_step_a;
reg memory_load_step_b;
always @(posedge clk_vga) if (render_ce) memory_load_step_pre_first <= dot_memory_load_first_in_frame || dot_memory_load_first_in_line_matched || dot_memory_load_first_in_line;
always @(posedge clk_vga) if (render_ce) memory_load_step_pre       <= dot_memory_load;
always @(posedge clk_vga) if (render_ce) memory_load_step_a         <= memory_load_step_pre;
always @(posedge clk_vga) if (render_ce) memory_load_step_b         <= memory_load_step_a;

reg [15:0] memory_start_line;
always @(posedge clk_vga) if (render_ce) if(memory_load_step_pre_first) memory_start_line <= memory_address;

reg [4:0] memory_row_scan_reg;
always @(posedge clk_vga) if (render_ce) if(memory_load_step_pre_first) memory_row_scan_reg <= memory_row_scan;

reg memory_row_scan_double;
// The on-demand interface exposes logical rows, with VGA doublescan already
// removed from scanline_height. Advance the framebuffer after every request
// instead of applying the CRTC's physical two-scanline repeat a second time.
wire scanline_skip_vertical_repeat = ONDEMAND_SCANOUT &&
	(crtc_vertical_doublescan || crtc_row_max == 5'd1);
// Only the CRTC doublescan bit repeats rows here. Maximum scan line 1 already
// repeats each row through crtc_row_max; also toggling this flag would show
// every row four times (the upper half of a mode 13h frame).
wire memory_doublescan = ONDEMAND_SCANOUT ? 1'b0 : crtc_vertical_doublescan;
always @(posedge clk_vga) if (render_ce) begin
	if(memory_doublescan && (dot_memory_load_first_in_frame || dot_memory_load_first_in_line_matched)) memory_row_scan_double <= 1'b1;
	else if(memory_doublescan && dot_memory_load_first_in_line && ~vz_rep) memory_row_scan_double <= ~memory_row_scan_double;
	else if(~memory_doublescan || dot_memory_load_vertical_retrace_start) memory_row_scan_double <= 1'b0;
end

//do not change charmap in the middle of a character row scan
reg [2:0] memory_char_map_a;
always @(posedge clk_vga) if (render_ce) begin
	if(dot_memory_load_first_in_frame || dot_memory_load_first_in_line_matched || (dot_memory_load_first_in_line && memory_row_scan == 5'd0))  memory_char_map_a <= seq_char_map_a;
end

reg [2:0] memory_char_map_b;
always @(posedge clk_vga) if (render_ce) begin
	if(dot_memory_load_first_in_frame || dot_memory_load_first_in_line_matched || (dot_memory_load_first_in_line && memory_row_scan == 5'd0))  memory_char_map_b <= seq_char_map_b;
end

// Latch Start Address and Byte Panning at Vertical Retrace Start
reg [15:0] memory_address_start_reg;
always @(posedge clk_vga) if (render_ce || scanline_request_accept) begin
	if(scanline_request_accept && scanline_frame_start) memory_address_start_reg <= crtc_address_start[15:0] + { 14'd0, crtc_address_byte_panning };
	else if(dot_memory_load_vertical_retrace_start) memory_address_start_reg <= crtc_address_start[15:0] + { 14'd0, crtc_address_byte_panning };
end

// Latch Horizontal Panning at Vertical Retrace End
reg [3:0] memory_panning_reg;
always @(posedge clk_vga) if (render_ce || scanline_request_accept) begin
	if(scanline_request_accept && scanline_frame_start) memory_panning_reg <= attrib_panning_value;
	else if(dot_memory_load_first_in_line_matched && attrib_panning_after_compare_match) memory_panning_reg <= 4'd0;
	else if(dot_memory_load_vertical_retrace_end) memory_panning_reg <= attrib_panning_value;
end

reg [15:0] memory_address;
always @(posedge clk_vga) if (render_ce) begin
	if(dot_memory_load_first_in_line_matched)  memory_address <= 16'd0;
	else if(dot_memory_load_first_in_frame)    memory_address <= memory_address_start_reg;
	else if(dot_memory_load_first_in_line)     memory_address <= (vz_rep || (!scanline_skip_vertical_repeat &&
	                                                             (memory_row_scan_double || memory_row_scan_reg < crtc_row_max))) ? memory_start_line :
	                                                                                                                              memory_start_line + { 6'd0, crtc_address_offset[8:0], 1'b0 };
	else if(dot_memory_load)                   memory_address <= memory_address + 16'd1;
end

reg [4:0] memory_row_scan;
always @(posedge clk_vga) if (render_ce) begin
	if(dot_memory_load_first_in_line_matched)  memory_row_scan <= 5'd0;
	else if(dot_memory_load_first_in_frame)    memory_row_scan <= (crtc_row_preset <= crtc_row_max) ?     crtc_row_preset : 
	                                                                                                      5'd0;
	else if(dot_memory_load_first_in_line)     memory_row_scan <= (scanline_skip_vertical_repeat) ?       5'd0 :
	                                                              (vz_rep || memory_row_scan_double) ?    memory_row_scan_reg :
	                                                              (memory_row_scan_reg == crtc_row_max) ? 5'd0 : 
	                                                                                                      memory_row_scan_reg + 5'd1;
end

// Memory Address Counter Address Bits [15:0]
wire [15:0] memory_address_step_1 =
	(crtc_address_doubleword)?  { memory_address[13:0], memory_address[15:14] } :
	(crtc_address_byte)?        memory_address :
	(crtc_address_bit0)?        { memory_address[14:0], memory_address[15] } :
	                            { memory_address[14:0], memory_address[13] };

// Frame Buffer Address Decoder
wire [15:0] memory_address_step_2 = {
	memory_address_step_1[15],
	(crtc_address_bit14)?           memory_address_step_1[14] : memory_row_scan[1],
	(crtc_address_bit13)?           memory_address_step_1[13] : memory_row_scan[0],
	memory_address_step_1[12:0]
};

reg [15:0] memory_address_reg_final;
always @(posedge clk_vga) if (render_ce) if(memory_load_step_pre) memory_address_reg_final <= memory_address;

//------------------------------------------------------------------------------

wire [7:0] plane_ram_q [3:0];

//------------------------------------------------------------------------------ memory address (txt)

// The character select function is enabled when the Character Font Select A/B values differ
wire char_map_select = (memory_char_map_a != memory_char_map_b);

// Attribute bit 3 selects between the two character sets. When both fields name the same map, that map
// is displayed, whichever it is: a font loaded into block 1-7 and selected for both sets (INT 10h
// AX=1103h BL=05h for block 1) must not fall back to map 0.
wire [2:0] memory_txt_map_number = plane_ram_q[1][3] ? memory_char_map_b : memory_char_map_a;

// Note: In 64kb mode (16kb per plane) when seq_access_256kb is not set, only character maps 0 (offset 0k) and 4 (offset 8k) are available
wire [2:0] memory_txt_font_sel = seq_access_256kb ? memory_txt_map_number : { memory_txt_map_number[2], 2'b00 };

// Font character bitmap address
wire [15:0] memory_txt_address = { memory_txt_font_sel[1:0], memory_txt_font_sel[2], plane_ram_q[0][7:0], memory_row_scan_reg[4:0] };

//------------------------------------------------------------------------------ plane ram (4 * 64kb)

vga_plane_ram #(.USE_URAM(USE_URAM)) plane_ram_0
(
	.clk_sys         (clk_sys),
	.clk_vga         (clk_vga),
	.host_address    (host_address),
	.host_writedata  (host_writedata[0]),
	.host_write      (general_enable_ram && host_write && host_write_plane_mask[0]),
	.host_readdata   (host_ram_q[0]),
	.video_enable    (render_ce && dot_memory_load_active && ~seq_screen_disable),
	.video_address   (memory_address_step_2),
	.video_readdata  (plane_ram_q[0])
);

vga_plane_ram #(.USE_URAM(USE_URAM)) plane_ram_1
(
	.clk_sys         (clk_sys),
	.clk_vga         (clk_vga),
	.host_address    (host_address),
	.host_writedata  (host_writedata[1]),
	.host_write      (general_enable_ram && host_write && host_write_plane_mask[1]),
	.host_readdata   (host_ram_q[1]),
	.video_enable    (render_ce && dot_memory_load_active && ~seq_screen_disable),
	.video_address   (memory_address_step_2),
	.video_readdata  (plane_ram_q[1])
);

vga_plane_ram #(.USE_URAM(USE_URAM)) plane_ram_2
(
	.clk_sys         (clk_sys),
	.clk_vga         (clk_vga),
	.host_address    (host_address),
	.host_writedata  (host_writedata[2]),
	.host_write      (general_enable_ram && host_write && host_write_plane_mask[2]),
	.host_readdata   (host_ram_q[2]),
	.video_enable    (render_ce && dot_memory_load_active && ~seq_screen_disable),
	.video_address   (memory_load_step_a ? memory_txt_address : memory_address_step_2),
	.video_readdata  (plane_ram_q[2])
);

vga_plane_ram #(.USE_URAM(USE_URAM)) plane_ram_3
(
	.clk_sys         (clk_sys),
	.clk_vga         (clk_vga),
	.host_address    (host_address),
	.host_writedata  (host_writedata[3]),
	.host_write      (general_enable_ram && host_write && host_write_plane_mask[3]),
	.host_readdata   (host_ram_q[3]),
	.video_enable    (render_ce && dot_memory_load_active && ~seq_screen_disable),
	.video_address   (memory_address_step_2),
	.video_readdata  (plane_ram_q[3])
);

//------------------------------------------------------------------------------

reg [7:0] plane_ram [3:0];

always @(posedge clk_vga) if (render_ce) if(memory_load_step_a) plane_ram[0] <= plane_ram_q[0];
always @(posedge clk_vga) if (render_ce) if(memory_load_step_a) plane_ram[1] <= plane_ram_q[1];
always @(posedge clk_vga) if (render_ce) if(memory_load_step_a) plane_ram[2] <= plane_ram_q[2];
always @(posedge clk_vga) if (render_ce) if(memory_load_step_a) plane_ram[3] <= plane_ram_q[3];

//------------------------------------------------------------------------------

reg [5:0] plane_shift_cnt;
always @(posedge clk_vga) if (render_ce) begin
	if(memory_load_step_b)              plane_shift_cnt <= 6'd1;
	else if(plane_shift_cnt == 6'd34)   plane_shift_cnt <= 6'd0;
	else if(plane_shift_cnt != 6'd0)    plane_shift_cnt <= plane_shift_cnt + 6'd1;
end

wire plane_shift_enable = 
	(~(seq_dotclock_divided) && plane_shift_cnt >= 6'd1) ||
	(  seq_dotclock_divided  && plane_shift_cnt >= 6'd1 && plane_shift_cnt[0]);

wire plane_shift_9dot =
	~(seq_8dot_char) && plane_shift_enable &&
	(~(seq_dotclock_divided) && plane_shift_cnt == 6'd9) ||
	(  seq_dotclock_divided  && plane_shift_cnt == 6'd17);

//------------------------------------------------------------------------------ shift register control

wire [7:0] plane_shift_value [3:0];

assign plane_shift_value[3] =
	(graph_shift_mode==2'd0) ? plane_ram[3] :
	(graph_shift_mode==2'd1) ? { plane_ram[2][7],plane_ram[2][5],plane_ram[2][3],plane_ram[2][1], plane_ram[3][7],plane_ram[3][5],plane_ram[3][3],plane_ram[3][1] } :
	                           { plane_ram[0][7],plane_ram[0][3],plane_ram[1][7],plane_ram[1][3], plane_ram[2][7],plane_ram[2][3],plane_ram[3][7],plane_ram[3][3] };

assign plane_shift_value[2] =
	(graph_shift_mode==2'd0) ? plane_ram[2] :
	(graph_shift_mode==2'd1) ? { plane_ram[2][6],plane_ram[2][4],plane_ram[2][2],plane_ram[2][0], plane_ram[3][6],plane_ram[3][4],plane_ram[3][2],plane_ram[3][0] } :
	                           { plane_ram[0][6],plane_ram[0][2],plane_ram[1][6],plane_ram[1][2], plane_ram[2][6],plane_ram[2][2],plane_ram[3][6],plane_ram[3][2] };

assign plane_shift_value[1] =
	(graph_shift_mode==2'd0) ? plane_ram[1] :
	(graph_shift_mode==2'd1) ? { plane_ram[0][7],plane_ram[0][5],plane_ram[0][3],plane_ram[0][1], plane_ram[1][7],plane_ram[1][5],plane_ram[1][3],plane_ram[1][1] } :
	                           { plane_ram[0][5],plane_ram[0][1],plane_ram[1][5],plane_ram[1][1], plane_ram[2][5],plane_ram[2][1],plane_ram[3][5],plane_ram[3][1] };

assign plane_shift_value[0] =
	(graph_shift_mode==2'd0) ? plane_ram[0] :
	(graph_shift_mode==2'd1) ? { plane_ram[0][6],plane_ram[0][4],plane_ram[0][2],plane_ram[0][0], plane_ram[1][6],plane_ram[1][4],plane_ram[1][2],plane_ram[1][0] } :
	                           { plane_ram[0][4],plane_ram[0][0],plane_ram[1][4],plane_ram[1][0], plane_ram[2][4],plane_ram[2][0],plane_ram[3][4],plane_ram[3][0] };

reg [7:0] plane_shift [3:0];

integer shift_i;
always @(posedge clk_vga) if (render_ce) begin
	for (shift_i = 0; shift_i < 4; shift_i = shift_i + 1) begin
		if(memory_load_step_b)      plane_shift[shift_i] <= plane_shift_value[shift_i];
		else if(plane_shift_enable) plane_shift[shift_i] <= { plane_shift[shift_i][6:0], 1'b0 };
	end
end

//------------------------------------------------------------------------------

reg [7:0] plane_txt_shift;

wire blink_txt_value;
wire blink_cursor_value;

wire txt_blink_enabled = attrib_blinking && plane_ram[1][7] && blink_txt_value;

wire txt_underline_enable = plane_ram[1][2:0] == 3'b001 && crtc_row_underline == memory_row_scan_reg;

wire txt_cursor_enable =
	~(crtc_cursor_off) &&
	blink_cursor_value &&
	memory_address_reg_final == crtc_address_cursor + { 14'd0, crtc_cursor_skew } &&
	crtc_cursor_row_start <= memory_row_scan_reg && memory_row_scan_reg <= crtc_cursor_row_end;

wire [7:0] plane_txt_shift_value =
	(txt_blink_enabled)                         ? 8'd0 : 
	(txt_underline_enable || txt_cursor_enable) ? 8'hFF : 
	                                              plane_ram_q[2];

always @(posedge clk_vga) if (render_ce) begin
	if(memory_load_step_b) plane_txt_shift <= plane_txt_shift_value;
	else if(plane_shift_enable) plane_txt_shift <= { plane_txt_shift[6:0], 1'b0 };
end

// Monochrome Emulation (e.g. MDA/Hercules): Mode 7 Palette (ET4000)
// 0 = 0/3 = Black
// 8 = 1/3 = Black (??? but should have been dark gray = 1/3 = 18-bit RGB 15h 15h 15h ???)
// 7 = 2/3 = White
// F = 3/3 = High Intensity White
// Note:
// Normal 2/3 text becomes 3/3 intensity when the foreground intensity bit is set.
// Foreground text becomes 1/3 intensity when it's set to 0/3, but only under Reverse Video, not under Non-Display.
wire txt_mono_non_display   = (plane_ram[1][6:4] == 3'b000) && (plane_ram[1][2:0] == 3'b000); // 00h, 08h, 80h, 88h
wire txt_mono_reverse_video = (plane_ram[1][6:4] == 3'b111) && (plane_ram[1][2:0] == 3'b000); // 70h, 78h, F0h, F8h

// In alphanumeric modes bit 3 of the attribute byte can control:
// - Foreground intensity (default)
// - Switch between character maps (when character maps a and b differ)
//
// There seems to be conflicting information about bit 3 controlling both of the above functions simultaneously or
// whether the foreground intensity should be disabled when character map select is active.
//
// Some demo's (e.g. Prehistorik 2 cracktro by Hybrid) rely on both functions to be active simultaneously,
// so this seems to be the more compatible behavior?
`ifdef AO486_VGA_TXT_ATTRIBUTE_BYTE_BIT_3
reg [3:0] txt_foreground;
// When character map select is active the attribute byte bit 3 controls only character map switching and not the foreground intensity.
always @(posedge clk_vga) if (render_ce) if (memory_load_step_b) begin
	if (attrib_mono_emulation) txt_foreground <= { plane_ram[1][3] && ~txt_mono_non_display, {3{ ~txt_mono_non_display && ~txt_mono_reverse_video }} };
	else                       txt_foreground <= { ~char_map_select & plane_ram[1][3], plane_ram[1][2:0] }; // Hybrid cracktro does not show the Hybrid logo
end
`else
reg [3:0] txt_foreground;
// Allow the attribute byte bit 3 to simultaneously control both character map switching and the foreground intensity.
always @(posedge clk_vga) if (render_ce) if (memory_load_step_b) begin
	if (attrib_mono_emulation) txt_foreground <= { plane_ram[1][3] && ~txt_mono_non_display, {3{ ~txt_mono_non_display && ~txt_mono_reverse_video }} };
	else                       txt_foreground <= plane_ram[1][3:0]; // Hybrid cracktro OK
end
`endif

reg [3:0] txt_background;
always @(posedge clk_vga) if (render_ce) if (memory_load_step_b) begin
	if (attrib_mono_emulation) txt_background <= { ~attrib_blinking && plane_ram[1][7] && txt_mono_reverse_video, {3{ txt_mono_reverse_video }} };
	else                       txt_background <= { ~attrib_blinking && plane_ram[1][7], plane_ram[1][6:4] };
end

// Duplicate the 8th dot to the 9th when the 3 most significant bits of the character number are 3'b110 (0xC0-0xDF range).
// The box-drawing characters from 0xB0 to 0xBF are not extended, as they do not point to the right and so do not require extending.
wire txt_line_graphic_char = (plane_ram[0][7:5] == 3'b110);

//------------------------------------------------------------------------------

wire [3:0] pel_input;

reg [3:0] pel_input_last;
always @(posedge clk_vga) if (render_ce) if(plane_shift_enable) pel_input_last <= pel_input;

reg pel_line_graphic_char;
always @(posedge clk_vga) if (render_ce) if(plane_shift_enable) pel_line_graphic_char <= txt_line_graphic_char;

reg [3:0] pel_background;
always @(posedge clk_vga) if (render_ce) if(plane_shift_enable) pel_background <= txt_background;

assign pel_input =
	(plane_shift_9dot && ((attrib_9bit_same_as_8bit && pel_line_graphic_char) || txt_underline_enable))?   pel_input_last :
	(plane_shift_9dot)?                                                                                    pel_background :

	(attrib_graphic_mode)?  { plane_shift[3][7], plane_shift[2][7], plane_shift[1][7], plane_shift[0][7] } :
	(plane_txt_shift[7])?   txt_foreground :
	                        txt_background;

//------------------------------------------------------------------------------

wire [3:0] pel_after_enable = attrib_mask & pel_input;

//APA blinking logic (undocumented)
wire [3:0] pel_after_blink =
	(attrib_graphic_mode && attrib_blinking && blink_txt_value)?    { 1'b1, pel_after_enable[2:0] } :
	(attrib_graphic_mode && attrib_blinking)?                       pel_after_enable ^ 4'b1000 :
	                                                                pel_after_enable;

reg [39:0] pel_shift_reg;
always @(posedge clk_vga) if (render_ce) if(plane_shift_enable) pel_shift_reg <= { 4'd0, pel_after_blink, pel_shift_reg[35:4] };

wire [7:0] pel_after_panning = pel_shift_reg[memory_panning_reg[3] ? 0 : 4*(memory_panning_reg+4'd1) +: 8];

reg plane_shift_enable_last;
always @(posedge clk_vga) begin
	// A row request resumes a paused raster. Do not inherit the previous row's
	// shift edge, because 256-color pixels are assembled from two nibbles.
	if(scanline_request_accept) plane_shift_enable_last <= 1'b0;
	else if(render_ce)          plane_shift_enable_last <= plane_shift_enable;
end

reg pel_color_8bit_cnt;
always @(posedge clk_vga) begin
	// Re-establish the high/low-nibble phase at every on-demand row boundary.
	if(scanline_request_accept)                         pel_color_8bit_cnt <= 1'b0;
	else if(render_ce) begin
		if(plane_shift_enable && ~plane_shift_enable_last) pel_color_8bit_cnt <= 1'b0;
		else                                               pel_color_8bit_cnt <= ~pel_color_8bit_cnt;
	end
end

reg [7:0] pel_color_8bit_buffer;
always @(posedge clk_vga) if (render_ce) begin
	if(pel_color_8bit_cnt) pel_color_8bit_buffer <= pel_after_panning;
end
//------------------------------------------------------------------------------

reg vgareg_blank;
reg vgaprep_not_displaying;

wire [5:0] pel_palette;
wire [5:0] host_palette_q;

dpram_difclk #(4,6) internal_palette_ram
(
	.clk_a          (clk_sys),
	.address_a      (attrib_io_index[3:0]),
	.data_a         (io_writedata[5:0]),
	.wren_a         (attrib_io_write && attrib_io_index < 5'h10 && ~attrib_pas),
	.enable_a       (1'b1),
	.q_a            (host_palette_q),

	.clk_b          (clk_vga),
	// The look-up is not gated with the blanking (it was: ~vgareg_blank). That gate is the blanking one
	// dot late, and this look-up is a dot ahead of the DAC's: when the horizontal blanking ends in the
	// character right before the picture, with no border character between them, the look-ups of the
	// first picture dots were skipped and they showed the previous value, the border colour. The VGA
	// BIOS's 800x600 sets (blanking end = the last character of the line) are like that: the first
	// column of the picture was black on the analog port and over direct video, two columns in the
	// 16-colour mode. IBM's tables leave a border character or two, so it never showed there. The
	// output is forced to black during blanking further down (dac_gate), so nothing else changes.
	.enable_b       (render_ce && attrib_pas && ~seq_screen_disable),
	.address_b      (pel_after_panning[3:0]),
	.q_b            (pel_palette)
);

// Attribute Controller - Register 14h - Color Select
// --------------------------------------------------
// Source: dosbox-x - vga_attr.cpp
`ifdef AO486_VGA_COLOR_SELECT
// Normal VGA/SVGA behavior:
// - Ignore color select in 256-color mode entirely.
// - Otherwise, if attrib_color_bit5_4_enable is enabled, replace bits 5-4 with bits 1-0 of color select.
// - Always replace bits 7-6 with bits 3-2 of color select.
wire [7:0] pel_color_index = 
	(attrib_pelclock_div2) ? { pel_color_8bit_buffer[3:0], pel_color_8bit_buffer[7:4] } : // 256-color
	                         { attrib_color_bit7_6_value, attrib_color_bit5_4_enable ? attrib_color_bit5_4_value : pel_palette[5:4], pel_palette[3:0] }; // internal palette
`else
// Tseng ET4000AX behavior (according to how COPPER.EXE treats the hardware) and according to real hardware:
// - If attrib_color_bit5_4_enable is enabled, replace bits 7-4 of the
//   color index with the entire color select register. COPPER.EXE line fading
//   tricks will not work correctly otherwise.
// - If attrib_color_bit5_4_enable is not enabled, then do not apply any Color Select register bits.
//   This is contrary to standard VGA behavior that would always apply Color
//   Select bits 3-2 to index bits 7-6 in any mode other than 256-color mode.
wire [7:0] pel_color_index = 
	(attrib_pelclock_div2) ? { attrib_color_bit5_4_enable ? { attrib_color_bit7_6_value, attrib_color_bit5_4_value } : pel_color_8bit_buffer[3:0], pel_color_8bit_buffer[7:4] } : // 256-color
	                         { attrib_color_bit5_4_enable ? { attrib_color_bit7_6_value, attrib_color_bit5_4_value } : { 2'b0, pel_palette[5:4] }, pel_palette[3:0] }; // internal palette
`endif

wire [7:0] pel_dac_index = 
	(vgaprep_not_displaying) ? attrib_color_overscan :
	(fb_native)              ? fb_pixel : // native SVGA: pixel fetched from the DDR3 framebuffer (svga_linebuf)
	(~attrib_pas)            ? 8'h00 : // 0 according to Intel documentation, attrib_color_overscan according to ET4000 documentation?
	                           pel_color_index;

assign vga_lf_ce         = render_ce;
assign vga_lf_nd         = vgaprep_not_displaying;

//------------------------------------------------------------------------------ dac

wire [17:0] dac_color;
wire [17:0] dac_read_q;

dpram_difclk #(8,18) dac_ram
(
	.clk_a          (clk_sys),
	.address_a      (dac_is_read? dac_read_index : dac_write_index),
	.data_a         ({ dac_write_buffer, io_writedata[5:0] }),
	.wren_a         (io_c_write && io_address == 4'h9 && dac_cnt == 2'd2),
	.enable_a       (1'b1),
	.q_a            (dac_read_q),

	.clk_b          (clk_vga),
	.enable_b       (render_ce && ~seq_screen_disable),   // not gated with the blanking: see internal_palette_ram
	.address_b      (pel_dac_index & dac_mask),
	.q_b            (dac_color)
);

always @(posedge clk_sys) begin
	vga_pal_d  <= { dac_write_buffer, io_writedata[5:0] };
	vga_pal_a  <= dac_write_index;
	vga_pal_we <= io_c_write && io_address == 4'h9 && dac_cnt == 2'd2;
end

//------------------------------------------------------------------------------ host io read

always @(posedge clk_sys) begin
	io_readdata <= host_io_read_wire;
	if(io_c_read_valid) begin
		if(io_address == 4'h1 && attrib_io_index <= 5'hF) io_readdata <= host_palette_q;
		if(io_address == 4'h9 && ~dac_is_read)            io_readdata <= 8'h3F;
		if(io_address == 4'h9 && dac_cnt == 2'd0)         io_readdata <= dac_read_q[17:12];
		if(io_address == 4'h9 && dac_cnt == 2'd1)         io_readdata <= dac_read_q[11:6];
		if(io_address == 4'h9 && dac_cnt == 2'd2)         io_readdata <= dac_read_q[5:0];
	end
end

//------------------------------------------------------------------------------ sequencer

wire vertical_doublescan = crtc_vertical_doublescan || crtc_row_max == 5'd1;
wire render_vertical_doublescan = ONDEMAND_SCANOUT ? 1'b0 : vertical_doublescan;

// Logical dimensions of the low-resolution stream selected below. Text mode
// retains its ninth character dot; VGA pixel/doublescan replication is
// removed because HDMI performs the scaling.
wire [12:0] scanline_base_width = seq_8dot_char ?
	{1'b0, vga_width, 3'b000} :
	({1'b0, vga_width, 3'b000} + {4'b0000, vga_width});
wire [12:0] scanline_width_full = attrib_pelclock_div2 ?
	{2'b00, vga_width, 2'b00} :
	(scanline_base_width >> (seq_dotclock_divided ? 1 : 0));
assign scanline_width = scanline_width_full > 13'd1024 ? 11'd1024 :
	scanline_width_full[10:0];
assign scanline_height = vertical_doublescan ? {1'b0, vga_height[10:1]} :
	vga_height;

// VGA
localparam [2:0] VGA_H_TOTAL_EXTRA = 3'd4; // +5 = +4 zero-based
localparam [0:0] VGA_V_TOTAL_EXTRA = 1'd1; // +2 = +1 zero-based

reg  [3:0] dot_cnt;
reg  [8:0] horiz_cnt;
reg [10:0] vert_cnt;

wire  [8:0] horiz_total    = crtc_horizontal_total + VGA_H_TOTAL_EXTRA;
wire [10:0] vert_total_crtc = crtc_vertical_total  + VGA_V_TOTAL_EXTRA;
// TV output: a 449-row (70 Hz) frame is padded with blank overscan rows to 524 rows,
// 60.05 Hz at the unchanged 31.47 kHz line rate, so the 15 kHz raster made from it
// has 262 lines and a TV locks to it. Every programmed event (display end, blanking,
// retrace) happens at its own row; only the wrap to row 0 comes later. Frames of
// 524 rows or more (the 60 Hz 480-line modes, SVGA) are left alone.
// TV output "Fill": every 5th display scanline is shown twice (a 6/5 vertical zoom, 200 rows
// into 240 TV lines) by holding the scanline counter and the memory fetch for one more
// physical line. Only the legacy raster (not the framebuffer fetcher) and only pictures
// under 460 lines; the 480-line modes fill a TV frame as they are. The padding above
// counts the inserted lines so the frame still ends at 524 rows where there is room.
wire        vz_active = vga_vzoom && (crtc_vertical_display_size < 11'd460);
// For the framebuffer fetcher, which requests raster line n+2 at the end of line n:
// does line n+2 repeat line n+1? Evaluated during line n from the same state the
// scanline counter uses at this line's hsync (the display end, where the fetcher
// looks, comes before the hsync).
wire        vz_rep_next   = vz_active && vde && ~vz_rep && (vz_cnt == 3'd4);                 // n+1 repeats n
wire  [2:0] vz_cnt_next   = (vz_cnt == 3'd4 || ~vde) ? 3'd0 : vz_cnt + 1'd1;                    // vz_cnt during n+1
wire        vde_next      = (vert_cnt + 1'd1) <= crtc_vertical_display_size;
assign      vga_lf_rep2   = vz_active && ~vz_rep_next && vde_next && (vz_cnt_next == 3'd4);   // n+2 repeats n+1
reg         vz_rep;        // the physical line in progress repeats the previous scanline
reg   [2:0] vz_cnt;        // display scanlines mod 5
reg   [7:0] vz_ins;        // lines inserted this frame
wire [10:0] vert_total_pad = (vga_vstretch && (vert_total_crtc + vz_ins) < 11'd523) ? (11'd523 - vz_ins) : vert_total_crtc;
// Frame parity: the 15 kHz stage makes one output line of two input rows, so an even row
// count gives a frame of whole output lines (progressive, no half line anywhere) and an
// odd one the half-line offset between fields that interlace needs (525 rows = 262.5
// lines per field). Physical rows = vert_total + 1 + inserted lines.
wire        vert_par_even  = vert_total_pad[0] ^ vz_ins[0];   // 1: the physical row count is even
wire [10:0] vert_total     = (vga_vstretch && (vert_par_even == vga_vodd)) ? vert_total_pad + 1'd1 : vert_total_pad;
// In TV mode everything from the vertical retrace start to the end of the (padded) frame is
// blanked, overscan rows included: the TV stage centres the picture from the run of lines
// with DE, and the bottom overscan rows would otherwise start that run 75 padding rows
// too early. Guarded so a retrace programmed inside the display area cannot cut the picture.
wire        vert_stretch   = vga_tvmode && (vert_cnt >= crtc_vertical_retrace_start) && (vert_cnt > crtc_vertical_display_size);

wire hde = horiz_cnt < crtc_horizontal_display_size;
wire vde = vert_cnt <= crtc_vertical_display_size;

wire hbs = horiz_cnt      == crtc_horizontal_blanking_start;
wire hbe = horiz_cnt[5:0] == crtc_horizontal_blanking_end;
wire vbs = vert_cnt       == crtc_vertical_blanking_start;
wire vbe = vert_cnt[7:0]  == crtc_vertical_blanking_end;
reg [8:0] crtc_hrs_line;
reg [1:0] crtc_hrskew_line;
reg [4:0] crtc_hre_line;
wire hss = horiz_cnt      == crtc_hrs_line + crtc_hrskew_line;
wire hse = horiz_cnt[4:0] == crtc_hre_line + crtc_hrskew_line;
wire vss = vert_cnt       == crtc_vertical_retrace_start;
wire vse = vert_cnt[3:0]  == crtc_vertical_retrace_end;

wire horiz_2nd_to_last_cnt = (horiz_cnt == horiz_total - 1'd1);
wire horiz_last_cnt        = (horiz_cnt == horiz_total);
wire vert_first_cnt        = (vert_cnt  == 11'd0);
wire vert_last_cnt         = (vert_cnt  == vert_total);

reg dot_cnt_div;
always @(posedge clk_vga) begin
	if(scanline_request_accept)
		dot_cnt_div <= 1'b0;
	else if(render_ce)
		dot_cnt_div <= ~dot_cnt_div;
end

wire dot_cnt_enable = ~(seq_dotclock_divided) || dot_cnt_div;

//wire character_last_dot = dot_cnt_enable && dot_cnt == (seq_8dot_char ? 4'd7 : 4'd8);
wire character_last_dot = dot_cnt_enable && dot_cnt == { ~seq_8dot_char, {3{seq_8dot_char}} };

// dot_cnt (the dot counter) is clocked by dot_cnt_enable
always @(posedge clk_vga) begin
	if(scanline_request_accept)
		dot_cnt <= 4'd0;
	else if(render_ce && dot_cnt_enable) begin
		if (character_last_dot)   dot_cnt <= 4'd0;
		else                      dot_cnt <= dot_cnt + 1'd1;
	end
end

// horiz_cnt (the character counter) is clocked by character_last_dot
always @(posedge clk_vga) begin
	if(scanline_request_accept)
		horiz_cnt <= horiz_total - 1'b1;
	else if(render_ce && character_last_dot) begin
		if (horiz_last_cnt)       horiz_cnt <= 9'd0;
		else                      horiz_cnt <= horiz_cnt + 1'd1;
	end
end

// The horizontal retrace registers take effect at the next line. Demos that move
// the sync per scanline (Copper by S!P: CRTC 04h rewritten ~2 us after blanking
// starts, values 79..89 around the nominal 84) relied on ISA I/O being slow
// enough that the write lands after the current line's sync pulse. Here the write
// lands before it, and a value at or below the current position would skip this
// line's hsync (which also clocks the scanline counter) and drop the monitor's
// lock. Latching at the end of the line gives the real-hardware result.
always @(posedge clk_vga) if (render_ce) begin
	if (character_last_dot && horiz_last_cnt) begin
		crtc_hrs_line    <= crtc_horizontal_retrace_start;
		crtc_hrskew_line <= crtc_horizontal_retrace_skew;
		crtc_hre_line    <= crtc_horizontal_retrace_end;
	end
end
// vert_cnt (the scanline counter) is clocked by HSYNC
always @(posedge clk_vga) begin
	if(scanline_request_accept)
		vert_cnt <= scanline_y;
	else if(render_ce && character_last_dot && hss) begin
		if (vert_last_cnt) begin
			vert_cnt <= 11'd0;
			vz_rep   <= 1'b0;
			vz_cnt   <= 3'd0;
			vz_ins   <= 8'd0;
		end
		else if (vz_active && vde && ~vz_rep && vz_cnt == 3'd4) begin
			// hold: the next physical line shows this scanline again
			vz_rep <= 1'b1;
			vz_ins <= vz_ins + 1'd1;
		end
		else begin
			vert_cnt <= vert_cnt + 1'd1;
			vz_rep   <= 1'b0;
			vz_cnt   <= (vz_cnt == 3'd4 || ~vde) ? 3'd0 : vz_cnt + 1'd1;
		end
	end
end

// In on-demand mode this second, minimal CRTC runs at the programmed native
// pixel cadence. It preserves guest-visible display/retrace timing while the
// renderer above advances only for requested HDMI source rows.
reg [3:0] native_dot_cnt;
reg [8:0] native_horiz_cnt;
reg [10:0] native_vert_cnt;
reg native_dot_div;
reg native_vsync;
reg native_vblank;
reg native_vsync_last;
wire native_dot_enable = ~seq_dotclock_divided || native_dot_div;
wire native_character_last = native_dot_enable &&
	(native_dot_cnt == {~seq_8dot_char, {3{seq_8dot_char}}});
wire native_horiz_last = native_horiz_cnt == horiz_total;
wire native_vert_last = native_vert_cnt == vert_total;
wire native_hss = native_horiz_cnt ==
	(crtc_horizontal_retrace_start + crtc_horizontal_retrace_skew);
wire native_vss = native_vert_cnt == crtc_vertical_retrace_start;
wire native_vse = native_vert_cnt[3:0] == crtc_vertical_retrace_end;
wire native_vbs = native_vert_cnt == crtc_vertical_blanking_start;
wire native_vbe = native_vert_cnt[7:0] == crtc_vertical_blanking_end;
wire native_not_displaying = native_horiz_cnt >=
	crtc_horizontal_display_size || native_vert_cnt >
	crtc_vertical_display_size || native_vblank;
wire native_vblank_start = ce_video && native_character_last && native_hss &&
	native_vbs;
wire native_retrace_end = ce_video && native_vsync_last && ~native_vsync;

always @(posedge clk_vga) begin
	if(~vga_rst_n) begin
		native_dot_cnt <= 4'd0;
		native_horiz_cnt <= 9'd0;
		native_vert_cnt <= 11'd0;
		native_dot_div <= 1'b0;
		native_vsync <= 1'b0;
		native_vblank <= 1'b0;
		native_vsync_last <= 1'b0;
	end
	else if(ce_video) begin
		native_dot_div <= ~native_dot_div;
		native_vsync_last <= native_vsync;
		if(native_dot_enable) begin
			if(native_character_last) native_dot_cnt <= 4'd0;
			else native_dot_cnt <= native_dot_cnt + 1'b1;
		end
		if(native_character_last) begin
			if(native_horiz_last) native_horiz_cnt <= 9'd0;
			else native_horiz_cnt <= native_horiz_cnt + 1'b1;
			if(native_hss) begin
				if(native_vert_last) native_vert_cnt <= 11'd0;
				else native_vert_cnt <= native_vert_cnt + 1'b1;
				if(native_vss) native_vsync <= 1'b1;
				else if(native_vse) native_vsync <= 1'b0;
				if(native_vbs) native_vblank <= 1'b1;
				else if(native_vbe || native_vert_last)
					native_vblank <= 1'b0;
			end
		end
	end
end

always @(posedge clk_vga) begin
	if(~vga_rst_n) scanline_native_frames <= 32'd0;
	else if(ONDEMAND_SCANOUT && native_retrace_end)
		scanline_native_frames <= scanline_native_frames + 1'b1;
end

//------------------------------------------------------------------------------ dot memory load

// Horizontally offset -2 characters to prime the pipeline and add +1 extra character to accommodate horizontal panning
//localparam [1:0] PREFETCH_OFFSET    = 2'd2; // amount of horizontal characters needed to prime the pipeline before active display ouput starts
//localparam       EXTRA_PANNING_CHAR = 1'd1; // amount of horizontal characters needed extra at the end of each line to accommodate possible panning
//wire horiz_line_fetch = (horiz_total - PREFETCH_OFFSET < horiz_cnt) || (horiz_cnt <= crtc_horizontal_display_size - PREFETCH_OFFSET + EXTRA_PANNING_CHAR);
//wire horiz_line_fetch = (horiz_total - PREFETCH_OFFSET < horiz_cnt) || (horiz_cnt < crtc_horizontal_display_size);
//wire horiz_line_fetch = (horiz_total - PREFETCH_OFFSET < horiz_cnt) || hde;
wire horiz_line_fetch = horiz_2nd_to_last_cnt || horiz_last_cnt || hde;
wire vert_frame_fetch = vde;

//reg dot_memory_load_dot_cnt;
//always @(posedge clk_vga) if (ce_video) begin
//	//dot_memory_load_dot_cnt <= (  seq_8dot_char  && ~(seq_dotclock_divided) &&   dot_cnt_enable  && dot_cnt == 4'd1) || // dot_cnt == 4'b0001   e.g. mode 03 or mode 13
//	//                           (  seq_8dot_char  &&   seq_dotclock_divided  && ~(dot_cnt_enable) && dot_cnt == 4'd5) || // dot_cnt == 4'b0101   e.g. mode 0d
//	//                           (~(seq_8dot_char) && ~(seq_dotclock_divided) &&   dot_cnt_enable  && dot_cnt == 4'd2) || // dot_cnt == 4'b0010   e.g. mode 07
//	//                           (~(seq_8dot_char) &&   seq_dotclock_divided  && ~(dot_cnt_enable) && dot_cnt == 4'd6);   // dot_cnt == 4'b0110   e.g. mode 00_400
//	dot_memory_load_dot_cnt <= (seq_dotclock_divided ^ dot_cnt_enable) && dot_cnt == { 1'b0, seq_dotclock_divided, ~seq_8dot_char, seq_8dot_char };
//end

//wire dot_memory_load_dot_cnt = 
//	(  seq_8dot_char  && ~(seq_dotclock_divided) && dot_cnt_enable && dot_cnt == 4'd2) || // dot_cnt == 4'b0010   e.g. mode 03 or mode 13
//	(  seq_8dot_char  &&   seq_dotclock_divided  && dot_cnt_enable && dot_cnt == 4'd5) || // dot_cnt == 4'b0101   e.g. mode 0d
//	(~(seq_8dot_char) && ~(seq_dotclock_divided) && dot_cnt_enable && dot_cnt == 4'd3) || // dot_cnt == 4'b0011   e.g. mode 07
//	(~(seq_8dot_char) &&   seq_dotclock_divided  && dot_cnt_enable && dot_cnt == 4'd6);   // dot_cnt == 4'b0110   e.g. mode 00_400
wire dot_memory_load_dot_cnt = dot_cnt_enable && dot_cnt == { 1'b0, seq_dotclock_divided, ~(seq_8dot_char & seq_dotclock_divided), seq_8dot_char ~^ seq_dotclock_divided };

assign dot_memory_load_active                = horiz_line_fetch && vert_frame_fetch;
assign dot_memory_load                       = dot_memory_load_dot_cnt && dot_memory_load_active;
assign dot_memory_load_first_in_line         = dot_memory_load_dot_cnt && horiz_2nd_to_last_cnt && vde;
assign dot_memory_load_first_in_frame        = dot_memory_load_first_in_line && vert_first_cnt;
assign dot_memory_load_first_in_line_matched = dot_memory_load_first_in_line && (
	// svga_et4000: when vertical line doubling is active use aligned line compare
	vert_cnt == (ONDEMAND_SCANOUT && vertical_doublescan ?
		(crtc_line_compare >> 1) :
		crtc_line_compare + (~vertical_doublescan || crtc_line_compare[0]))
);

//------------------------------------------------------------------------------ blink rate

reg [5:0] blink_cnt;
always @(posedge clk_vga) begin
	if(ONDEMAND_SCANOUT ? native_retrace_end :
		(render_ce && dot_memory_load_vertical_retrace_end))
		blink_cnt <= blink_cnt + 6'd1;
end

assign blink_txt_value    = blink_cnt[5]; // = VSYNC rate divided by 32
assign blink_cursor_value = blink_cnt[4]; // = VSYNC rate divided by 16

//------------------------------------------------------------------------------ vga timing signals

//reg vgaprep_dot_timing;
//always @(posedge clk_vga) if (ce_video) begin
//	//vgaprep_dot_timing <= (  seq_8dot_char  && ~(seq_dotclock_divided) && dot_cnt_enable && dot_cnt == 4'd5) || // dot_cnt == 4'b0101   e.g. mode 03 or mode 13
//	//                      (  seq_8dot_char  &&   seq_dotclock_divided  && dot_cnt_enable && dot_cnt == 4'd6) || // dot_cnt == 4'b0110   e.g. mode 0d
//	//                      (~(seq_8dot_char) && ~(seq_dotclock_divided) && dot_cnt_enable && dot_cnt == 4'd6) || // dot_cnt == 4'b0110   e.g. mode 07
//	//                      (~(seq_8dot_char) &&   seq_dotclock_divided  && dot_cnt_enable && dot_cnt == 4'd7);   // dot_cnt == 4'b0111   e.g. mode 00_400
//	vgaprep_dot_timing <= dot_cnt_enable && dot_cnt == { 2'b01, ~seq_8dot_char | seq_dotclock_divided, seq_8dot_char ^ seq_dotclock_divided };
//end

//wire vgaprep_dot_timing = 
//	(  seq_8dot_char  && ~(seq_dotclock_divided) &&   dot_cnt_enable  && dot_cnt == 4'd6) || // dot_cnt == 4'b0110   e.g. mode 03 or mode 13
//	(  seq_8dot_char  &&   seq_dotclock_divided  && ~(dot_cnt_enable) && dot_cnt == 4'd7) || // dot_cnt == 4'b0111   e.g. mode 0d
//	(~(seq_8dot_char) && ~(seq_dotclock_divided) &&   dot_cnt_enable  && dot_cnt == 4'd7) || // dot_cnt == 4'b0111   e.g. mode 07
//	(~(seq_8dot_char) &&   seq_dotclock_divided  && ~(dot_cnt_enable) && dot_cnt == 4'd8);   // dot_cnt == 4'b1000   e.g. mode 00_400
wire vgaprep_dot_timing = (seq_dotclock_divided ^ dot_cnt_enable) && dot_cnt == { ~seq_8dot_char & seq_dotclock_divided, {2{seq_8dot_char | ~seq_dotclock_divided}}, seq_8dot_char ~^ seq_dotclock_divided };

// Split blanking into non-wraparound and wraparound blanking to be able to present top blanking as active display to the scaler

// Horizontal Blanking (Excluding Blanking Wraparound)
reg vgaprep_horiz_blank_no_wraparound;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) begin
		if      (hbs)                                                            vgaprep_horiz_blank_no_wraparound <= 1'b1;
		else if ((hbe || horiz_last_cnt) && vgaprep_horiz_blank_no_wraparound)   vgaprep_horiz_blank_no_wraparound <= 1'b0;
	end
end

// Horizontal Blanking Wraparound (when hbe happens in the next line (blanking characters at the left side of the next line))
reg vgaprep_horiz_blank_wraparound;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) begin
		if      (~hbe && vgaprep_horiz_blank_no_wraparound && horiz_last_cnt)    vgaprep_horiz_blank_wraparound <= 1'b1;
		else if ( hbe && vgaprep_horiz_blank_wraparound)                         vgaprep_horiz_blank_wraparound <= 1'b0;
	end
end

reg [8:0] horiz_overscan_left;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) begin
		if (hbe && vgaprep_horiz_blank_no_wraparound && horiz_cnt < horiz_total) horiz_overscan_left <= horiz_total - horiz_cnt;
		else if   (vgaprep_horiz_blank_no_wraparound && horiz_last_cnt)          horiz_overscan_left <= 9'd0;
	end
end

// Vertical Blanking (Excluding Blanking Wraparound)
reg vgaprep_vert_blank_no_wraparound;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) if (hss) begin
		if      (vbs)                                                            vgaprep_vert_blank_no_wraparound <= 1'b1;
		else if ((vbe || vert_last_cnt) && vgaprep_vert_blank_no_wraparound)     vgaprep_vert_blank_no_wraparound <= 1'b0;
	end
end

// Vertical Blanking Wraparound (when vbe happens in the next frame (blanking lines at the top of the next frame))
// Note: crtc_vertical_blanking_end == 8'd0 means blanking ends at scanline 0 (the wrap from vert_last_cnt to 0),
// e.g. S3 Vision864 640x480@75Hz (CR06=0xF3 VT=500, CR15=0xE0, CR16=0x00), so row 0 is active, not blanked.
reg vgaprep_vert_blank_wraparound;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) if (hss) begin
		if      (~vbe && (crtc_vertical_blanking_end != 8'd0) && vgaprep_vert_blank_no_wraparound && vert_last_cnt)      vgaprep_vert_blank_wraparound <= 1'b1;
		else if ( vbe && vgaprep_vert_blank_wraparound)                          vgaprep_vert_blank_wraparound <= 1'b0;
	end
end

reg [10:0] vert_overscan_top;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) begin
		if (vbe && vgaprep_vert_blank_no_wraparound && vert_cnt < vert_total)    vert_overscan_top <= vert_total - vert_cnt;
		else if   (vgaprep_vert_blank_no_wraparound && vert_last_cnt)            vert_overscan_top <= 11'd0;
	end
end

wire vgaprep_blank_no_wraparound = vgaprep_horiz_blank_no_wraparound || vgaprep_vert_blank_no_wraparound;
wire vgaprep_blank_wraparound    = vgaprep_horiz_blank_wraparound    || vgaprep_vert_blank_wraparound;
//wire vgaprep_horiz_blank = vgaprep_horiz_blank_no_wraparound || vgaprep_horiz_blank_wraparound;
wire vgaprep_vert_blank  = vgaprep_vert_blank_no_wraparound  || vgaprep_vert_blank_wraparound;
wire vgaprep_blank = vgaprep_blank_no_wraparound || vgaprep_blank_wraparound;

// Horizontal Sync
reg vgaprep_horiz_sync;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) begin
		if      (hss)                          vgaprep_horiz_sync <= 1'b1;
		else if (hse && vgaprep_horiz_sync)    vgaprep_horiz_sync <= 1'b0;
		//else if (hbe && vgaprep_horiz_sync)    vgaprep_horiz_sync <= 1'b0; // also end horizontal sync at horizontal blanking end?
	end
end

// One vertical sync pulse per frame (ao486 #247). A program that moves the vertical retrace start to a later
// line while the retrace of this frame is already over would otherwise get a second pulse in the same frame.
// Earthworm Jim 2 sets up 60 Hz and then times the distance between two retraces: a short first measurement
// (below 14.25 ms) makes it leave PIT channel 0 for channel 2. Without the extra pulse that first frame reads
// long instead, which the game accepts.
reg frame_vsync_occurred;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) if (hss) begin
		if      (vss)                          frame_vsync_occurred <= 1'b1;
		else if (vert_last_cnt)                frame_vsync_occurred <= 1'b0;
	end
end

// Vertical Sync
reg vgaprep_vert_sync;
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) if (hss) begin
		if      (vss && ~frame_vsync_occurred) vgaprep_vert_sync <= 1'b1;
		else if (vse && vgaprep_vert_sync)     vgaprep_vert_sync <= 1'b0;
		//else if (vbe && vgaprep_vert_sync)     vgaprep_vert_sync <= 1'b0; // also end vertical sync at vertical blanking end?
	end
end

// Display Enabled
always @(posedge clk_vga) if (render_ce) begin
	if (vgaprep_dot_timing) begin
		if ((horiz_last_cnt || hde) && vde)    vgaprep_not_displaying <= 1'b0;
		else                                   vgaprep_not_displaying <= 1'b1;
	end
end

//------------------------------------------------------------------------------ Pulse: VBS, VSS, VSE

// Input Status 1 Register - bit 0
assign host_io_not_displaying = ONDEMAND_SCANOUT ? native_not_displaying :
	(vgaprep_not_displaying || vgaprep_blank); // 0=active_display, 1=(overscan||blank||sync)
// Input Status 1 Register - bit 3
assign host_io_vertical_retrace = ONDEMAND_SCANOUT ? native_vsync :
	vgaprep_vert_sync;

reg vgaprep_vert_blank_last;
always @(posedge clk_vga) if (render_ce) vgaprep_vert_blank_last <= vgaprep_vert_blank;
reg render_vertical_retrace_last;
always @(posedge clk_vga) if (render_ce) render_vertical_retrace_last <= vgaprep_vert_sync;

assign dot_memory_load_vertical_blank_start = ONDEMAND_SCANOUT ?
	native_vblank_start : (vgaprep_vert_blank && ~vgaprep_vert_blank_last);
assign dot_memory_load_vertical_retrace_start = vgaprep_vert_sync &&
	~render_vertical_retrace_last;
assign dot_memory_load_vertical_retrace_end = ~vgaprep_vert_sync &&
	render_vertical_retrace_last;

//------------------------------------------------------------------------------ vga output

// TV output: the overscan border has no place in a TV raster (its 8 dots a side would push
// the 640-pixel line into the sync), so it is hidden whatever the Border option says.
wire hide_overscan = ~vga_border || vga_tvmode;

always @(posedge clk_vga) begin
	if(scanline_request_accept) vgareg_blank <= 1'b1;
	else if(render_ce) vgareg_blank <= vgaprep_blank || vert_stretch; // blanking gates DAC
end

reg vgareg_blank_n;
always @(posedge clk_vga) begin
	if(scanline_request_accept) vgareg_blank_n <= 1'b0;
	else if(render_ce) vgareg_blank_n <= ~(vgaprep_blank_no_wraparound || vert_stretch || (hide_overscan && vgaprep_not_displaying)); // omit blanking wraparound to show top blanking as active display; the TV-mode padding rows are blank
end
reg vga_blank_n_pre;
always @(posedge clk_vga) begin
	if(scanline_request_accept) vga_blank_n_pre <= 1'b0;
	else if(render_ce) vga_blank_n_pre <= vgareg_blank_n;
end

reg vgareg_horiz_sync;
always @(posedge clk_vga) if (render_ce) vgareg_horiz_sync <= (vgaprep_horiz_sync && crtc_timing_enable)? ~(general_hsync) : general_hsync;
reg vgareg_vert_sync;
always @(posedge clk_vga) if (render_ce) vgareg_vert_sync <= (vgaprep_vert_sync && crtc_timing_enable)? ~(general_vsync) : general_vsync;

always @(posedge clk_vga) if (render_ce) vga_horiz_sync <= vgareg_horiz_sync;
always @(posedge clk_vga) if (render_ce) vga_vert_sync  <= vgareg_vert_sync;


// Real sync polarity as programmed by the BIOS (used by the analog output; the
// sync signals themselves get polarity-normalized by the MiSTer framework).
assign vga_hsync_neg = general_hsync;
assign vga_vsync_neg = general_vsync;

// Native 16bpp: the fetched RGB value replaces the palette lookup inside the
// display window, sampled at the same stage as the DAC RAM address (same latency).
reg [23:0] fb_rgb_q;
reg        fb_bypass_q;
// Native 24bpp: the pixel assembly delivers a pixel two dots after its dot, so the
// gates that open the bypass and blank the colour follow the display window two
// dots behind as well; otherwise the last pixel's two trailing dots fell outside
// both and column 639 was black (release 7 to 13).
reg  [1:0] nd_dly24, bl_dly24;
always @(posedge clk_vga) if (render_ce) begin
	nd_dly24 <= {nd_dly24[0], vgaprep_not_displaying};
	bl_dly24 <= {bl_dly24[0], vgareg_blank};
end
wire nd_gate = fb_native24 ? nd_dly24[1] : vgaprep_not_displaying;
wire bl_gate = fb_native24 ? bl_dly24[1] : vgareg_blank;
always @(posedge clk_vga) if (render_ce) begin
	fb_rgb_q    <= fb_rgb;
	fb_bypass_q <= fb_native16 && ~nd_gate;
end

// The DAC is dark while the sequencer is held in reset (Sequencer 00h bit 0 or 1 clear), as it is while
// the screen is switched off: a real sequencer stops there, so nothing is serialised (ao486 #248).
wire       dac_gate  = ~seq_async_reset_n || ~seq_sync_reset_n || seq_screen_disable || bl_gate;
wire [7:0] vga_r_nxt = dac_gate ? 8'd0 : fb_bypass_q ? fb_rgb_q[23:16] : { dac_color[17:12], dac_color[17:16] };
wire [7:0] vga_g_nxt = dac_gate ? 8'd0 : fb_bypass_q ? fb_rgb_q[15:8]  : { dac_color[11:6],  dac_color[11:10] };
wire [7:0] vga_b_nxt = dac_gate ? 8'd0 : fb_bypass_q ? fb_rgb_q[7:0]   : { dac_color[5:0],   dac_color[5:4]   };
reg [7:0] vga_r_pre, vga_g_pre, vga_b_pre;
always @(posedge clk_vga) if (render_ce) begin
	vga_r_pre <= vga_r_nxt;
	vga_g_pre <= vga_g_nxt;
	vga_b_pre <= vga_b_nxt;
end

// A real VGA card has a pipeline between the CRTC and the DAC that the sync
// signals do not pass through, so its pixels come out later than the raw CRTC
// timing: two character clocks in graphics modes, three in text modes. IBM's
// register sets count on it: with those delays the picture starts 144 dots
// after the hsync leading edge in every graphics mode (640x480: sync 96 + the
// standard back porch 48) and 162 dots in text (720x400: 108 + 54). That holds
// for the 40-column sets as well, whose sync is longer (112 and 126 dots) and
// ends at the line wrap, so their back porch is 32 and 36 dots. One monitor
// preset fits every DOS mode.
// This block was tuned for the scaler, where only pixel/DE alignment matters:
// it emits pixels with the same latency as the sync, and it opens the display
// window (and the blanking around it) one character less one dot before the
// CRTC's line wrap. Delay pixels and DE together by the sum: three characters
// less one dot in graphics modes, four less one dot in text, a character being
// 8 or 9 dots, and twice that when the sequencer halves the dot clock (the
// 40-column modes 0, 1, 4, 5 and 0Dh). Sync is untouched and pixels stay
// aligned to DE, so the scaler path does not move. The delay line is a small
// RAM addressed by a free-running dot counter.
// (Up to release 16 the delay was two and three characters, on the belief that
// the window opened at the wrap. Every picture sat 7 or 8 dots early, and 15 or
// 17 dots early in the 40-column modes, which left 17 dots (0.68 us) between the
// end of the sync and the first pixel there. A monitor that takes its black
// level from that gap then read the picture's left edge as black and dropped
// whole colour channels: issue #2. tests/tb_vga_porch.sv measures the sync
// width, the porches and the window for each BIOS mode.)
// (native 24bpp: the BIOS mode counts one byte per dot, 2,384 tripled dots a line in
// 298 characters of eight, with its sync 256 of them long. The same pipeline of two
// character clocks puts a real card's picture 416 tripled dots after the sync's
// leading edge, 138.7 pixels, next to the 136 of the BIOS's 8 and 16 bpp 640x480
// modes. Three characters less one dot would be 23 here; the blanking gets 24 and the
// pixels 22, because the pixel assembly already adds two dots to the pixels but not
// to the blanking: the window then covers the last pixel to its end, and a pixel's
// three dots start on the pixel clock enable (22 + 2 is a multiple of 3), so the
// scaler and the capture sample the right pixel. Up to release 16 the figures were
// 46 and 48, "16 dots of 25 MHz", which put this one mode 8 pixels right of a real
// card's place. With both at 45 the last column was blanked and the picture sat one
// pixel to the right in the scaler, release 7 to 13.)
// The DAC's share comes on top. The VGA BIOS the core runs (Tseng's 8.00N) asks the DAC
// what it is, and for the kind this block answers as it sets the hsync one character
// later than its mode table says in every mode, and two characters later in mode 13h
// (the routine at 7A0Ah in the ROM adds to CRTC 5's sync delay field after the table is
// loaded; the VBE modes get one character too). It does that for these DACs only, so on
// a card with one of them the pixels must leave that much later, and the sync is moved
// to follow them. That is read from the BIOS code, not measured on a card; what speaks
// for it is that the BIOS's own 640x480 and 800x600 sets give exactly VESA's figures
// with that character added (48 and 88 dots from the end of the sync to the picture)
// and fall a character short of them without it. This block
// has no such latency: with that BIOS the sync alone moved, and every picture sat a
// character early against it, 136 instead of 144 dots after the sync's leading edge in
// the 80-column graphics modes, 153 instead of 162 in text, 128 in mode 13h and in the
// 40-column modes, whose back porch was then 16 and 18 dots. (On a CRT mode 13h sat
// eight dots left of the text picture; a RetroTINK on its default settings cut three
// pixels off the left edge of mode 13h and the EGA 320x200 mode, seven dots in 640x480:
// issue #3.) So the delay line gets
// the same dots again: a character, 8 or 9 dots, twice that with the sequencer's dot
// clock halved, and twice that in the 256-colour mode that holds a pixel for two dots
// (13h). With the BIOS's register values the picture is back on 144 and 162 in every
// mode; with IBM's own values, which no BIOS call leaves in the registers here, it is a
// character later, as on that card. (native 24bpp: a character is 8 of the tripled
// dots; the delay gets 9, the next figure that keeps a pixel's three dots on the pixel
// clock enable, 31 + 2 being a multiple of 3 again.)
wire [7:0] dac_dots  = fb_native24 ? 8'd9 : (seq_8dot_char ? 8'd8 : 8'd9) << ({1'b0, seq_dotclock_divided} + attrib_pelclock_div2);   // 8, 16 (graphics), 9, 18 (text)
// One less than the dot count above: the delay line's read is registered once more below (the RAM's
// output register, then the output registers), so the picture keeps the position it had.
wire [7:0] vid_dots  = (fb_native24 ? 8'd22 : ((seq_8dot_char ? 8'd24 : 8'd36) << seq_dotclock_divided) - 8'd1) + dac_dots;   // without the DAC's share: 23, 47 (graphics), 35, 71 (text)
wire [7:0] vid_delay = vid_dots - 8'd1;
reg [24:0] vid_dly [0:255];
reg  [7:0] vid_wr;
reg        vid_blank_24;     // native 24bpp: the blanking two dots behind the pixels (one register here, one below)
// The optional line-at-a-time renderer (ONDEMAND_SCANOUT) has no monitor to align to: it
// takes the pixels with upstream's latency, without the delay line.
generate if (ONDEMAND_SCANOUT) begin : g_out_ondemand
	always @(posedge clk_vga) begin
		if (render_ce) {vga_r, vga_g, vga_b, vga_blank_n} <= {vga_r_nxt, vga_g_nxt, vga_b_nxt, vgareg_blank_n};
		if (scanline_request_accept) vga_blank_n <= 1'b0;
	end
end else begin : g_out_delayed
	// The delay line is read into one register (vid_q: the RAM's output register, which keeps
	// Quartus inferring a RAM; a wire read turned it into 6,400 registers), and the pixels and
	// the blanking leave from there together: in every mode but 24bpp in the same register
	// write, in native 24bpp the blanking two dots behind the pixels (vid_blank_24, _24b).
	// (Release 14 had the other modes' blanking one dot behind the pixels: the first dot of
	// each line was cut and the last column black.)
	reg [24:0] vid_q;
	reg        vid_blank_24b;
	always @(posedge clk_vga) if (render_ce) begin
		vid_dly[vid_wr] <= {vga_r_pre, vga_g_pre, vga_b_pre, vga_blank_n_pre};
		vid_wr <= vid_wr + 1'd1;
		vid_q <= vid_dly[vid_wr - vid_delay];
		{vga_r, vga_g, vga_b} <= vid_q[24:1];
		vid_blank_24  <= vid_q[0];
		vid_blank_24b <= vid_blank_24;
		vga_blank_n   <= fb_native24 ? vid_blank_24b : vid_q[0];
	end
end endgenerate

//------------------------------------------------------------------------------

reg ce_div3;
always @(posedge clk_vga) begin
	reg [1:0] cnt;
	reg old_hs;

	if(render_ce) begin
		ce_div3 <= 0;
		cnt <= cnt + 1'd1;
		if(cnt >= 2) begin
			cnt <= 0;
			ce_div3 <= 1;
		end
		old_hs <= vga_horiz_sync;
		if(~old_hs & vga_horiz_sync) cnt <= 0;
	end
end

// Using the ce_video_reg register and dot_cnt_div instead of dot_cnt_enable fixes spikes in the vga_ce signal.
reg render_ce_reg;
always @(posedge clk_vga) render_ce_reg <= render_ce;
assign vga_dot_ce = render_ce_reg;

assign vga_ce = render_ce_reg & (
	(fb_native16)         ? fb_pix_ce : // native 16bpp: one dot per pixel; 24bpp: one per three dots
	(vga_flags[1:0] == 3) ? ce_div3 : 
	                        ~vga_lores | (                                                                                     // when in vga_lores mode (not 4x mode)...
	                                        ~(render_vertical_doublescan & vert_cnt[0]) &                                      // undo vertical doublescan when active (omits odd lines)
	                                        (attrib_pelclock_div2 ? pel_color_8bit_cnt : ~seq_dotclock_divided | ~dot_cnt_div) // undo horizontal pixel doubling when active (omits doubled pixels)
	                                     )
);

//------------------------------------------------------------------------------

always @(posedge clk_sys) begin
	vga_rd_seg     <= seg_rd;
	vga_wr_seg     <= seg_wr;
	vga_start_addr <= crtc_address_start;
	// The HPS framebuffer contains active pixels only. Including overscan here
	// makes its visible width exceed the scanline stride and wraps into the next row.
	vga_width      <= (crtc_horizontal_display_size <= crtc_horizontal_blanking_start) ? crtc_horizontal_display_size + 1'd1 : crtc_horizontal_blanking_start + 1'd1;
	vga_stride     <= crtc_address_offset;
	vga_height     <= (crtc_vertical_display_size <= crtc_vertical_blanking_start) ? crtc_vertical_display_size + 1'd1 : crtc_vertical_blanking_start + 1'd1;
	vga_flags      <= { vertical_doublescan,                        // vga_flags[3]   = vertical doublescan
	                    attrib_pelclock_div2,                       // vga_flags[2]   = 256-color
	                                                                // vga_flags[1:0] = color bit depth
	                    ~attrib_reg16[7] ?                 2'b00 :  // NOT Bypass internal palette (disables fb_en)
	                    (attrib_reg16[5:4] == 2) ?         2'b10 :  // 16bpp
	                    (crtc_reg37[7] && crtc_reg37[5]) ? 2'b11 :  // 24bpp
	                                                       2'b01 }; //  8bpp
	vga_off        <= 1'd0;
end

//------------------------------------------------------------------------------

// native SVGA line fetcher: raster-stage signals declared above
assign vga_lf_vsync      = vgaprep_vert_sync;
assign vga_lf_doublescan = vertical_doublescan;
assign vga_lf_dotdiv     = seq_dotclock_divided;

endmodule
