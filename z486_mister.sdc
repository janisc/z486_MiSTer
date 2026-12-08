derive_pll_clocks
derive_clock_uncertainty

# Reset/control-release paths are intentionally asynchronous.
# Cut them so TimeQuest reports real datapaths.
set_false_path -from [get_registers {*cpu_reset_n*}]
set_false_path -from [get_registers {*reset_sync_r*}]
set_false_path -from [get_registers {*boot_done*}]

# The segmentation adder (seg_linear) reaches the early-read accept
# (early_rd_present) only through the mem_linear_addr mux's complex/microcode
# leg, but early_rd_present requires the NON-complex demand leg (linear_early).
# Those are mutually exclusive (complex vs !complex), so seg_linear ->
# early_rd_present is a false path -- yet it otherwise dominates the worst
# cones across most sweep seeds.  Cut it so STA ranks on real datapaths.
set_false_path -through [get_nets {*seg_unit|Add0*}] \
               -through [get_nets {*early_rd_present*}]

# The dot-clock PLL (rtl/pll_video.v) is reprogrammed at run time, one clock family per
# video mode, up to 75.02 MHz (the 24 bpp family; 1024x768 runs at 64.99 MHz).
# derive_pll_clocks only knows the setting the IP was generated with, 14.16 MHz, so
# everything on this clock (the output FIFO's read side and the framework's whole video
# path behind CLK_VIDEO: scanlines, OSD, the analog output, the direct-video stage, the
# HDMI output registers, the scaler's input) was analysed for a 70 ns period and placed
# without a care: release 17's slowest path there took 16.5 ns in the slow corner, more
# than a period of the two fastest families. Give the clock its fastest period.
create_clock -name {emu|pll_video|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk} -period 13.300              [get_pins {emu|pll_video|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]

# The dot-clock PLL is asynchronous to everything else: its only
# crossing is the Gray-coded counter in dotclk_ce.v, synchronized in clk_sys.
set_clock_groups -asynchronous -group [get_clocks {*pll_video*}]

# Hardware debugger indirect state mux (DBG_SEL -> DBG_DATA) is only sampled by
# ARM MMIO reads separated by a dummy readback (~20+ clk_sys cycles), typically
# while clk_cpu is frozen. Give it a 2-cycle multicycle window so the 32:1 tap
# mux never competes with 85 MHz single-cycle CPU datapaths.
set_multicycle_path -to [get_registers {*u_hw_debug*dbg_data_q*}] -setup 2
set_multicycle_path -to [get_registers {*u_hw_debug*dbg_data_q*}] -hold 1
