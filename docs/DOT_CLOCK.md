# The dot clock: a real pixel clock as the raster's time base

A technical note on the pixel clock introduced in release 14 (`z486nv_20261014`). The
user-facing side, what it changes for each display and the trade-offs, is in the README; the
development history is on branch `exp/dot-clock-master`, every test build in
[`builds/`](../builds/BUILDS.md).

## Status

Verified on hardware (2026-10-14, test build `z486x_dotclk_20261013` build 12 and the release
binary, the same RTL at fitter seed 4):

- **Analog VGA on a CRT:** text, 13h, 12h, 640x480 in 8, 16 and 24 bpp, 800x600 and 1024x768
  (65 MHz) straight and complete, with the PLL locked and the renderer slaved in every mode and
  the output stage never re-centring.
- **15 kHz TV:** the same picture as release 13 in every mode a TV can show; 800x600 lands on the
  dark-green safe raster as before.
- **Direct video** (`direct_video=1`, HDMI-to-VGA dongle on the same CRT): every mode straight. The
  metadata packet the framework sends over HDMI reports pixel repetition 1 with the true width
  in every mode, and 3 in 24bpp where a pixel is three dots. Release 13 reports 3 in text, 4 in
  the 640-dot modes and 2 in 800x600 (see "Why" below).

A RetroTINK-4K on the direct-video output was not at hand; the owner of a RetroTINK-4K Pro who had
reported the blank band (issue #1) confirmed on release 14 that it is gone. Not tested: a Morph on
the direct-video output, and the HDMI scaler's behaviour at
mode switches over a long session (the scaler sees a new input clock at each switch, like it does
on cores that switch their video PLL). No game list was run on the release binary beyond the
owner's usual spot checks. The core sat at 98 % of the device then; "Cost" has the figure
since release 18. Release 14 also
carried a fix for a 24bpp bug present since release 7 (the picture sat one pixel right of its
blanking window and the last column was black), and that fix had a slip of its own: it routed
every other mode's blanking through one of the two registers meant for 24bpp, so release 14
cut the first dot of every line in all modes but 24bpp. Release 15 reads the delay line into
one register and takes the pixels and the blanking from it together (the RAM form; a wire read
turned the line into registers and the design no longer fit), measured exact afterwards with a
line of block characters and the DOTMODE ruler in text, 13h, 101h, 112h and 117h. The lesson is
in the testing: a probe for every mode class, not only the one being fixed.

## Why

Every release so far runs the whole video side on the 85 MHz system clock. The VGA block's dot
clock is a fractional enable: a 25.175 MHz dot lasts 3.376 clocks, which in practice is a mix of
3-clock and 4-clock dots; 28.322 MHz is 3.001 clocks, 35.9 MHz 2.37, 65 MHz 1.31. The
consequences, per output:

- **Analog port:** the DAC switches pixels on 85 MHz edges, so dot edges are off by up to 11.8 ns.
  A CRT does not show it below about 36 MHz; in the 65 and 75 MHz modes it shows as uneven
  one-pixel lines.
- **Direct video:** the HDMI clock is the 85 MHz clock and pixels last 3 or 4 clocks. The
  framework tells the scaler one integer repetition count (the length of the first pixel of a
  line, in clocks). A scaler that decimates by it gets 640 x 3.376 / 4 = 540 samples for a
  640-dot mode: issue #1, the RetroTINK-4K picture with a blank band. No profile can fix a
  non-integer ratio.
- **TV output:** the 15 kHz line store hides the 12 ns steps completely; fine as it was.

A real VGA card has a pixel clock synthesiser that is the master of the whole video chain, and
the host side is asynchronous to it. The branch takes that shape as far as this renderer allows.

## The shape

Three pieces, each small, the renderer untouched in principle:

1. **A reconfigurable PLL makes the dot clock** (`rtl/pll_video.v`): a fractional PLL with its VCO
   at 906.331 MHz (M = 18 plus a fractional part per family), output counter C0 divided per
   family. Seven families cover every mode the fork shows natively:

   | family | rate | modes | C0 |
   |---|---|---|---|
   | 0 | 25.175861 MHz | 640-dot modes: 13h, 12h, 640x480 in 8 and 16 bpp | /36 |
   | 1 | 28.322843 MHz | 720-dot text | /32 |
   | 2 | 32.518160 MHz | 1024x768 planar | /28 |
   | 3 | 35.892784 MHz | 800x600 | /26 |
   | 4 | 64.985607 MHz | 1024x768 framebuffer, 8 and 16 bpp | /14 |
   | 5 | 75.024065 MHz | 640x480 in 24 bpp, three dots a pixel | /12 |
   | 6 | 40.000000 MHz | 800x600, 132-column text (since release 23) | /23 |

   The rates of families 0 to 5 are nudged by a few hundred ppm from the nominal values so that a
   line is a whole number of 85 MHz cycles as well as of dots; both clocks come from the same 50 MHz
   reference. Family 6 is exact (M = 18.4) and the only odd divider (high 12, low 11).

2. **The renderer keeps its 85 MHz clock, but its pixel enable is slaved to the PLL**
   (`src/soc/dotclk_ce.v`): a Gray-coded counter in the dot-clock domain is sampled at 85 MHz and
   every advance becomes one enable, so the renderer produces exactly one dot per PLL cycle, in
   phase, with no accumulator and no restart trick at hsync. While the PLL is being reprogrammed
   the renderer falls back to its own fractional divider, as before.

3. **An output stage moves the raster into the dot-clock domain** (`src/soc/dot_resync.v`): a
   64-entry FIFO per raster (the primary one and the 15 kHz TV one), written at 85 MHz with one
   entry per dot and a marker on the first dot of each pixel, read at the dot clock. The read side
   pops one entry per clock and raises `CE_PIXEL` on the marked ones: every dot in most modes, one
   in three in 24bpp. The FIFO re-centres itself when empty or nearly full and holds centred while
   the renderer is not slaved, so every mode switch starts from the middle. `CLK_VIDEO` is the PLL
   output, `CE_PIXEL` the marker, so the analog DAC switches on dot boundaries and direct video is
   a standard 640x400@70, 720x400@70 or 800x600@60 timing at the true pixel clock with repetition
   1. The video cleaner, gamma, the mt32-pi overlay and the TV line store stay at 85 MHz in front
   of the FIFOs; the TV raster is sampled per dot into the second FIFO.

The PLL is reprogrammed by the framework's cut-down reconfiguration core
(`sys/pll_cfg/pll_cfg_hdmi.v`, the one MiSTer uses for the HDMI clock; releases 14 to 17 used
the full `altera_pll_reconfig` IP in `sys/pll_cfg/pll_cfg.v`), untouched, driven over its
Avalon slave by a small table machine (`src/soc/dot_pll_cfg.v`): per request six writes
(waitrequest mode, N bypassed, M, the fractional K, the output counter, start), each when the
core is not holding waitrequest, which it does until the sequence is through and the PLL has
relocked. A mode switch therefore goes: the VGA block selects a new family,
the table machine reprograms the PLL (about a millisecond), the renderer runs on its fallback
divider meanwhile, then the enable slaves to the PLL again and the FIFO re-centres. The HDMI
transmitter and the scaler see a new clock at each switch, as they do on cores that switch their
video PLL on the fly.

## Release 23: 40 MHz for clock index 4

The VGA BIOS selects ET4000 clock index 4 for 800x600 (VBE 102h, 103h, 113h, 114h) and its
132-column text modes. Up to release 22 the core gave every index from 3 up 35.9 MHz (family 3),
as ao486 and upstream do. The BIOS's 800x600 tables are VESA's 800x600@60 totals, 1056 dots by
628 lines, made for 40 MHz; on 35.9 MHz they gave 54.1 Hz and 34.0 kHz, a rate no card used (VESA's
36 MHz mode, 800x600@56, has 1024 by 625). Its 132-column modes have 1288-dot lines: 27.9 kHz on
35.9 MHz, 31.1 kHz on 40. ET4000 boards had 36 MHz at index 3 and 40 MHz at index 4, so index 4
now has family 6, 40.000 MHz (issue #7, whose report read the registers back and gave the PLL
values); index 3 and up stay at 35.9 MHz. The table machine (`src/soc/dot_pll_cfg.v`) sets the
counter's odd-division bit when the high and low counts differ, which only family 6 does;
`tests/tb_dot_pll_cfg.sv` checks it against the full reconfiguration IP, and that the bit clears
again on the next even family.

## Release 21: the renderer on 90 MHz

Since release 21 (upstream z486 20261222) the renderer runs on the 90 MHz CPU clock instead of
85 MHz; the VGA block's register side moved to the 45 MHz SoC clock (see
[HOW_IT_WORKS.md](HOW_IT_WORKS.md)). The PLL's six families and their rates are unchanged, so the
video timing on the port is release 20's to the dot. Their nudging was chosen so that a line is
a whole number of 85 MHz cycles; at 90 MHz it is not, and nothing needs it to be: the enable is
slaved to the PLL through registered Gray codes, which is exact at any ratio, one entry per dot.
The direct-video bench and the raster read-back from the hardware give release 20's figures in
every mode.

## Release 18: the smaller reconfiguration core

The block that retunes the pixel clock's PLL was Intel's full
reconfiguration core, 1,240 logic cells; it is now the cut-down copy of that core which the
MiSTer framework itself uses for the HDMI clock, about 220, with the same clock rates
measured on the hardware in every mode. The core fills 93 % of the FPGA instead of 98. Two
parts of the stock build are left out all the same: upstream's new hardware debugger
(`z486-dbg`; the stock core has it, and if you need it in the fork, open an issue) and the
framework's composite and S-Video encoder (`vga_mode=svideo` or `cvbs`), which was never
usable with this core as shipped.

## Cost

Measured on release 18 (fitter seed 11): 39,118 ALMs, 93 % of the device. The dot clock's own
parts: the reconfiguration block about 240 ALMs (the framework's cut-down core 216, the table
machine 27), the two FIFOs one M10K each and about 40 ALMs apiece, the enable module about 10;
the PLL is one of the free fractional PLLs. Releases 14 to 17 carried the full reconfiguration
IP instead, about 1,200 ALMs, and sat at 98 % (see "Lessons"). The HDMI PLL's setup slack is
marginal and seed-dependent (between -0.8 and +0.6 ns over the fourteen seeds of release 18's
sweep), so a seed sweep precedes any release; clk_sys timing is the usual z486 figure.
Release 19, on z486 20261211 with its larger CPU, fills 98 % again (41,028 ALMs) without the
dot clock's parts having grown, and there the HDMI PLL's slack was above zero for two of
seventeen seeds only.

## Diagnostics

Two read-only ports exist for checking the state from DOS (for instance with DEBUG's `i 2d8`):

- `2D8h`: bit 0 PLL locked, bit 1 the enable follows the PLL, bits 4:2 the family (table above),
  bit 5 the renderer slaved now, bit 6 reprogramming in progress, bit 7 the output stage running.
- `2D9h`: how many times the output stage has re-centred since power-up. It should stay at 0
  once a mode is on; it counts up by design at mode switches only if something is wrong.

## Lessons, for anyone touching this

- **The PLL's output is not on counter 0, and the fitter is the one who knows.** Three
  home-made DPRIO drivers (the last two matching the full IP's bus cycle for cycle in
  co-simulation) and a copy of the IP trimmed to one output counter all wrote the same register
  values, verified by read-back, and the PLL ignored every one of them on silicon; only the
  untouched IP changed the clock, and releases 14 to 17 paid about 1,200 ALMs for it. The reason
  was found on 2026-12-08: the IP does not write the counter the user names. Its counter-select
  cells (`lcell_cnt_sel_*`) are rewritten by the fitter after placement, so that "counter 0"
  becomes the physical counter the output sits on, which is counter 5 for this PLL as for the
  HDMI PLL (`PLLOUTPUTCOUNTER_..._Y5` in the fit report). The drivers wrote DPRIO register 00h,
  counter 0: the value landed, read back, and the output never changed. The framework's
  cut-down core writes counter 5 always, and it is what the core uses now. Two things follow.
  A simulation that is register-identical proves nothing about a primitive the tools patch
  after synthesis: the bench must tell the reference IP "counter 5". And after a framework
  update or a change to `pll_video`, the fit report must still show the output counter at Y5,
  and the clock rates must be measured on the card again. The fitter's seed is a third way to
  lose it: seeds 13 and 14 put the counter at Y7 (the same PLL, another regional clock) in the
  sweep of release 18 and again in that of release 19, and a build like that would keep its
  power-up dot clock in every mode. A location assignment for the counter holds it at Y5.
  Every seed then fits differently, and the three seeds built that way on 2026-12-12 came out
  slower on the CPU clock than the same seeds without it. The sweep for release 20, sixteen
  seeds with the assignment, came out in about the same range as release 19's sweep without it
  (-4.50 to -5.72 ns against -4.52 to -5.52), with the counter at Y5 in every seed, and since
  release 20 the project file carries the assignment. The fit report's line is still worth a look for the seed that is picked.
- **Never pin the video PLL.** With `CLK_VIDEO` on the dot clock the video PLL is the HDMI
  transmitter's clock source, and only the PLL at X89_Y1 reaches that clock driver.
- **Gray codes must be registers.** Gray pointers computed by logic from the binary counters and
  sampled by the other clock gave a mode-dependent fault (ragged line starts in text, the scaler
  losing lock), because both clocks share a reference and the sampling phases recur line after
  line. The pointers and their Gray codes are updated together.
- **One FIFO entry per dot, not per pixel.** With one entry per pixel the 24bpp mode (three dots
  a pixel, the renderer restarting its divide-by-three at every hsync, a line not a multiple of
  three) drifted a dot per line and re-centred a hundred times a second. The marker bit carries
  the pixel boundary instead.
- **A RAM read must be unconditional** (`q <= mem[rptr]` in its own always block), or Quartus
  builds the FIFO out of registers.

## Building

It builds like every release (`quartus_sh --flow compile`, a full compile after removing `db/`
and `incremental_db/`). Release 14 is fitter seed 4 of a five-seed sweep (the sweep tool sets the
seed per copy; the checked-in `z486_mister.qsf` carries the profile's default). The testbenches under `tests/`
(`tb_dot_pll_cfg.sv`, `tb_dot_resync.sv`) run with Icarus Verilog and cover the table machine
against the IP and the FIFO through rate switches, a dot-clock stop and a faster renderer.
