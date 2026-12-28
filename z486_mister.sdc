derive_pll_clocks
derive_clock_uncertainty

set clk_sys   {*|pll|pll_inst|altera_pll_i|*[0].*|divclk}
set clk_soc   {*|pll|pll_inst|altera_pll_i|*[2].*|divclk}
set clk_vga   {*|pll|pll_inst|altera_pll_i|*[3].*|divclk}
set clk_audio {pll_audio|pll_audio_inst|altera_pll_i|*[0].*|divclk}

# vga.v crosses clk_sys (clk_soc) <-> clk_vga via dual-clock BRAMs and 2-FF syncs;
# video_cleaner/gamma/video_freak/ascal consume clk_vga directly.
set_false_path -from [get_clocks $clk_sys]   -to [get_clocks $clk_vga]
set_false_path -from [get_clocks $clk_vga]   -to [get_clocks $clk_sys]
set_false_path -from [get_clocks $clk_soc]   -to [get_clocks $clk_vga]
set_false_path -from [get_clocks $clk_vga]   -to [get_clocks $clk_soc]

# Audio domain (24.576 MHz) uses internal CDC synchronizers to clk_soc/clk_sys.
set_false_path -from [get_clocks $clk_audio] -to [get_clocks $clk_sys]
set_false_path -from [get_clocks $clk_sys]   -to [get_clocks $clk_audio]
set_false_path -from [get_clocks $clk_audio] -to [get_clocks $clk_soc]
set_false_path -from [get_clocks $clk_soc]   -to [get_clocks $clk_audio]

# Reset/control-release and quasi-static OSD configuration paths are asynchronous
# to single-cycle CPU execution. Cut them so TimeQuest focuses on real datapaths.
set_false_path -from [get_registers {*cpu_reset_n*}]
set_false_path -from [get_registers {*reset_sync_r*}]
set_false_path -from [get_registers {*reset_soc_r*}]
set_false_path -from [get_registers {*boot_done*}]
set_false_path -from [get_registers {*osd_cfg_sys_r*}]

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
# mux never competes with single-cycle CPU datapaths.
set_multicycle_path -to [get_registers {*u_hw_debug*dbg_data_q*}] -setup 2
set_multicycle_path -to [get_registers {*u_hw_debug*dbg_data_q*}] -hold 1
