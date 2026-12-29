# How the native video output works

For developers. What a user sets and sees is in the [README](../README.md). The pixel clock
has its own document, [DOT_CLOCK.md](DOT_CLOCK.md); so have the Gravis UltraSound
([GUS.md](GUS.md)), the picture's place against the sync ([PICTURE_POSITION.md](PICTURE_POSITION.md))
and the Audio Boost fix ([AUDIO_BOOST.md](AUDIO_BOOST.md)).

## The raster, the TV output, the card and the sound card

The analog VGA port always carries the core's own raster: the real 25.175 and
28.322 MHz dot clocks (tripled for the 24bpp mode), 31.5 kHz lines at 70 Hz
(mode 13h, text) or 60 Hz (640x480), the sync polarity a VGA card uses
(400-line modes H-/V+, 350-line H+/V-, 480-line H-/V-), and the picture placed
after hsync where the VESA and IBM timing tables put it: 144 dots after the sync's
leading edge in the 640-dot graphics modes and 162 in text, with the register values the
core's VGA BIOS really sets, checked for each mode by `tests/tb_vga_porch.sv`. The SVGA framebuffer modes (8, 16 and
24bpp) are fetched from the DDR3 framebuffer line by line and shown the same way,
so the port never hands over to the scaler. The only OSD switch is `Analog
output`, which chooses the raster the port carries; the HDMI output is always the
scaler, and the exceptions in [DISPLAYS.md](DISPLAYS.md) are MiSTer.ini settings handled by the
framework. The `Border` option shows or hides the overscan border on both outputs (the framework
blanks the analog picture with the same signal the scaler crops to).

The raster is timed by a real pixel clock. A reconfigurable PLL
generates each mode's rate (25.175, 28.322, 32.5, 35.9 and 65 MHz, 75 MHz for 24-bit
colour, each nudged by a few hundred ppm so that a line is a whole number of cycles
of both clocks); the renderer keeps the system clock (85 MHz up to release 20, 90 MHz since
release 21) with its pixel enable slaved to the PLL's edges, and a small FIFO per raster re-times pixels and syncs
into the pixel-clock domain, so the DAC switches on dot boundaries and the HDMI
direct-video stream is a standard timing with repetition 1. The PLL is reprogrammed
at each mode switch by the framework's own cut-down reconfiguration core, the one it
uses for the HDMI clock.
[docs/DOT_CLOCK.md](DOT_CLOCK.md) has the pieces, the measurements and the
lessons; why it replaced the counter of the first thirteen releases, and what it
costs, is in [CHANGELOG.md](../CHANGELOG.md) under release 14.

In TV mode a line store (`src/soc/vga_tv15.sv`) sits between the raster and the
analog port. Every VGA line lasts 31.8 us whatever the mode, so the store captures
one line in two and plays it out over the time of two at half the dot rate: a
15.73 kHz line with TV sync widths (4.7 us sync, picture from 11.3 us after it). The
scan-doubled modes lose nothing, since each row was drawn twice; the other modes
lose every other row, or are shown as two fields when `Interlace` is selected. The
output vsync is placed from the measured frame so the picture sits centred in the
240 visible lines. With `TV frame rate` at `60 Hz` the CRTC pads the 70 Hz modes
with blank lines below the picture until the frame lasts a 60 Hz frame time, so no
frame is dropped or repeated; `Fill` makes the CRTC hold every fifth display
scanline for one more line, so 200 rows become 240. Anything the store cannot
convert (a line period off 31.8 us by more than 5 %, a frame outside 400 to 560
lines, no sync) switches the port to a self-timed 15.73 kHz, 60 Hz raster in dark
green on the first bad line, so the set never receives an out-of-range signal. The
scaler keeps the 31 kHz raster, and the OSD is mixed in after the conversion, so it
stays usable on the TV.

The emulated card identifies itself to chip detectors as an ET4000AX: port 3CB
implements only the bank bit for the second megabyte and reads back 11h for the
usual 33h probe, so SciTech UniVBE / Display Doctor 5.3a and later install and
provide VBE 2.0 (banked), while the 2 MB the BIOS reports are really usable (VBE
modes above 1 MB, the sixteen pages of 320x200 hi-colour). The RAMDAC is modelled
on the HiColor DAC the Tseng BIOS probes for, an SGS-Thomson STG1700-family part
(hidden command register behind four reads of 3C6h, indexed registers through the
same port; earlier versions of this text named a Sierra SC15025, which reaches its
extended registers through 3C7h and 3C8h), so the 15-bit or 16-bit
pixel format of the hi-colour modes is whatever the BIOS or the driver programmed.
The pel mask is applied to the pixels like a real DAC does. The 320x200 hi-colour
modes (halved dot clock, like mode 13h) are shown natively too, and a display-start
change takes effect at the next vertical retrace as on a real CRTC, so page
flipping is tear-free on the analog output. SciTech's VBETEST (in the SDD 5.3a
package) exercises all of this and is the fork's regression suite for the SVGA
framebuffer modes.

The Gravis UltraSound is xolod79's GF1 model (`src/soc/sound/gus/gf1.v`, unchanged up to
release 21, one output added in release 22) with a new wrapper around it. The model treats the chip's 9.88 MHz clock as a signal
it samples, so the wrapper generates that clock and holds it while the sample memory
answers; the memory can then be anything with a request and an acknowledge, here a
third master on the DDR3 port next to the framebuffer paths. The chip never notices
the slower memory, and the held clock is repaid afterwards, so the pitch stays right.
One consequence of the held clock (an access from the CPU has to wait for the chip's
memory cycle), the memory port, the cost and the tests are in
[docs/GUS.md](GUS.md), which also says how to put the same into the stock core.

## Two clocks since release 21

Upstream z486 20261222 splits the system into two clocks from one PLL: the CPU and the memory
paths on `clk_sys` at 90 MHz, the SoC (I/O bus, keyboard, disks, sound, the timers) on
`clk_soc` at 45 MHz. Upstream also moves the VGA block's raster to the 45 MHz clock, because its
SVGA modes go to the scaler and never need a fast raster. The fork's native output renders those
modes itself, 1024x768 at 65 MHz and the 24-bit mode at 75 MHz, so the fork keeps the raster
on `clk_sys` (`clk_vga = clk_sys` in `z486_mister.sv`). The VGA block's register side runs on
`clk_soc` as upstream's: the 2:1 pairing of the same PLL that upstream's own profiles below
70 MHz use. The line fetcher (`svga_linebuf`) and the TV line store run with the raster.

The Gravis UltraSound moves to `clk_soc` with the other sound devices, since its I/O, DMA and
interrupt partners are there. Its DDR3 adapter (`gus_ddr.sv`) stays on `clk_sys` beside the port
it shares with the line fetcher and the CPU's framebuffer path. A bridge in `system.sv` carries
the memory requests between them in the pattern upstream uses for DMA: a request is sampled once
per `clk_soc` cycle, the answer is held until `clk_soc` has seen it.
[GUS.md](GUS.md) has what that does to the chip clock.

## The main memory in the DDR3 since release 22

Upstream z486 20261228 moves the CPU's main memory from the SDRAM module into the HPS DDR3,
behind its `ddr3_guest_backend`, and no SDRAM module is needed any more. The fork's own users of
the DDR3 (the boot loader, the CPU's path into the SVGA framebuffer, the line fetcher of the
native SVGA picture, and the Gravis UltraSound's sample memory at 3E00_0000h) share one port as
before; that port is now the backend's pass-through, which takes one request at a time and
serves it between the CPU's own memory traffic. Two things follow:

- **The line fetcher claims the port before it waits for it** (`system.sv`): the backend shows
  busy whenever the CPU is at work and gives way only to a request that is already being held.
- **The Gravis UltraSound reads its samples through a cache** (`gus_ddr.sv`): a voice read can
  meet the CPU's traffic on the port, so the adapter keeps 8 KB of samples in block RAM, fetches
  each voice's next word ahead of time, and lets a voice wait at most 2 microseconds.
  [GUS.md](GUS.md) has the details and the measurements.

Two fixes of release 22 come from flynnsbit's fork of this one, each checked here on a capture
of the direct-video output with `tests/programs/EDGECOLS`:

- **The 320-wide hi-colour modes** (10Dh, 10Eh) halve the dot clock, as mode 13h does, so each
  pixel lasts two of the raster's pixel enables. The line fetcher (`svga_linebuf.sv`) moved on
  to the next pixel after the first of the two, and the picture came out one pixel to the left:
  the first column never appeared, and the last one showed what follows the line. It now moves
  on after the second (`tests/tb_svga_linebuf_dotdiv.sv` checks every enable of a line).
- **A vertical blanking end of 0** (CRTC register 16h): when the blanking runs past the end of the
  frame, the VGA block (`vga.v`, upstream's file) ends it at the horizontal sync of the line whose
  number matches register 16h, which leaves that line blank; with 0 the picture's first line was
  lost. No wrap-around is set when the register is 0.

The release also brings compile-time switches in the framework's `MISTER_DISABLE_*` manner, for
builds that need room or a test feature (a release build sets none): `Z486NV_NO_GUS` leaves out
the Gravis UltraSound and its menu lines, `Z486NV_NO_TV15` the 15 kHz TV output, and
`Z486NV_NO_NATIVE_FB` the line fetcher, so the SVGA framebuffer modes reach the analog port
through the scaler as on ao486. `Z486NV_GUS_DIAG` adds the GUS's counters, its ports 2DEh/2DFh
(read by `tests/programs/GUSDIAG`) and a menu switch between three ways of reading the sample
memory. A switch only removes or adds logic; with none set the design is the release's.

## Corrections to the VGA model (release 18)

**Five small corrections in the VGA block,** each found by reading the code against the
standard or taken from ao486: the Character Map Select register shows the font block it
names when both of its fields name the same block; write mode 3 applies the logical
function (AND, OR, XOR) as the other write modes do; the CRTC index register reads back at
3B4h as well as at 3D4h; the screen is dark while the sequencer is held in reset (ao486
#248); and a program that moves the vertical retrace during a frame gets one sync pulse
per frame, not two (ao486 #247). `tests/programs/vga3.asm` is a DOS program that shows the
first three on any PC, a real one included.

## Carried over at the merge of upstream 20261211 (release 19)

**The fork's part is small this time.** The Gravis UltraSound's wait line is carried over
into upstream's rewritten I/O adapter, and a bench holds it there (`tests/tb_iobus_wait.sv`).
The audio mix's DC blocker takes its 48 kHz tick from a register, as in the version of that
fix which ao486 merged. The VGA block, the pixel clock and both outputs are release 18's.

## What the fork changes in the MiSTer framework (`sys/`)

The `sys/` folder is MiSTer's framework as upstream z486 carries it. The fork changes two of
its files, in four places; everything else in it is upstream's. When the framework is updated,
these are the places to carry over, with the reason for each and what to check afterwards.

| Where | What | Why | Check after an update |
|---|---|---|---|
| `sys_top.v`: the `emu` instance and the `VGA_HS` / `VGA_VS` pins | Two ports from the core, `VGA_HS_POS` and `VGA_VS_POS`, that make the analog port's sync positive-going | A VGA card tells the monitor the number of lines by the sync polarities (400 lines H-/V+, 350 H+/V-, 480 H-/V-) and the monitor sizes the picture by them; the framework always sends negative sync | The picture's height on a VGA CRT in a 350-line and a 400-line mode |
| `sys_top.v`: in front of `vga_osd` | A second raster for the analog port only: ports `VGA_ALT_EN`, `VGA_ALT_R/G/B`, `VGA_ALT_HS/VS/DE` and a multiplexer | The 15 kHz TV output: the analog port carries the TV raster while the scaler, and so HDMI, keeps the 31 kHz one; the OSD is mixed in behind the multiplexer and stays usable on the TV | `Analog output: TV 15kHz` on a TV, the HDMI picture unchanged beside it |
| `sys_top.v`: the direct-video stage | The stream's data enable closes one line before the vertical sync, not three (`vcnt == vsz - 1`) | VESA's 800x600 has one blank line before the vertical sync; with three, its last picture line was outside the enable and never reached a direct-video device (release 18) | `tests/tb_dv_sink` (the case with 800x600's vertical timing), and 800x600's bottom line behind an HDMI-to-VGA adapter |
| `ascal.vhd` | The template's fix of 2026-08-22 (`baaeff6`): the scaler's output state is reset at every vsync | A black HDMI picture after many video-mode changes; upstream z486's copy is older | Nothing to carry over once upstream's `ascal.vhd` has it |

Four more places lean on the framework without changing it:

- `src/soc/dot_pll_cfg.v` uses `sys/pll_cfg/pll_cfg_hdmi.v`, the framework's cut-down PLL
  reconfiguration core, which always writes output counter 5. After an update, or after a
  change to `rtl/pll_video.v`, the fit report must still show the PLL's output counter at
  `PLLOUTPUTCOUNTER_..._Y5`, and the clock rates must be measured on the hardware again
  ([docs/DOT_CLOCK.md](DOT_CLOCK.md), "Lessons"). The fitter's seed moves it too:
  seeds 13 and 14 put it at Y7 in the sweep of release 18 and again in that of release 19.
  Since release 20 a location assignment in `z486_mister.qsf` holds the counter there.
- `z486_mister.sdc` constrains the dot clock for its fastest rate. It is read after
  `sys/sys_top.sdc`, whose derived clock for that PLL is its power-up 14 MHz.
- `z486_mister.qsf` sets the framework's own switch `MISTER_DISABLE_YC`, which leaves the
  composite and S-Video encoder out. Up to release 19 it also set `MISTER_NEAREST_ONLY`,
  with which `sys_top.v` builds the scaler with nearest neighbour only and a single frame
  buffer: the filters of the Video processing menu did nothing (issue 6).
- `tests/dv_sink_prep.py` cuts the direct-video stage, `sync_fix` and `csync` out of
  `sys_top.v` to build its bench, and stops with a message when a piece is not where it was:
  a framework update that moves them shows up there first.

One thing to expect: since May 2026 the MiSTer template keeps the `emu` ports in an include
file (`sys/emu_ports.vh`). Upstream z486's copy of the framework is older; when it moves to
that layout, the port additions of the first two rows go into that file.
