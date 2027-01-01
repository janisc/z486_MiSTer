# How the fork is tested

What is done before a release, what the tests have turned up in games, and the record of
each release. If a game misbehaves for you, this is where to see whether it was ever tried.

## The kinds of checks

Every release binary is tried on real hardware before it goes out: a VGA CRT on the
analog port and an HDMI display, and for the changes that touch them a 15 kHz TV, an
HDMI-to-VGA adapter on direct video and a scaler behind it. Around that there are six
kinds of checks:

- The fork's own DOS test programs: register and mode dumps, retrace counters, edge
  blocks and a pixel ruler that are measured column by column on a capture in every
  mode class, VRAM banking, a resident INT 10h logger, memory and DMA read-back tests
  for the Gravis UltraSound. Most of them are in
  [`tests/programs`](../tests/programs/README.md); the debug floppy is described in
  [`builds/BUILDS.md`](../builds/BUILDS.md).
- SciTech's VBETEST in every colour depth, including 16-page 320x200 hi-colour page
  flipping, as the regression suite for the SVGA framebuffer modes.
- An automatic boot check: a script loads launcher after launcher from a 349-title
  collection and takes screenshots until the picture holds still. Since release 17 it
  also photographs the CRT for every title and compares each end screen with the
  previous release's. A release gets a part of the collection, a few dozen titles, not
  all of it.
- Simulation where the right answer is a number: `tests/tb_vga_porch.sv` holds the sync
  width, the gaps and the picture window of each mode, with the register values the VGA
  BIOS really leaves behind, against the timing tables; `tests/tb_dv_sink` puts the VGA
  block, the core's output stage and the framework's direct-video stage in a row and checks
  what an HDMI device receives against what MiSTer tells it. A camera then measures the
  picture's place on the CRT.
- A read-back from the hardware, since release 18: a script sets fourteen modes and
  compares what the MiSTer framework itself measures (the distance from each sync to the
  picture, the size, the pixel repetition) with a table, and another times a fixed number
  of frames in each clock family to see that the pixel clock really runs at its rate.
  Neither needs a display.
- A look at the scaled HDMI picture, since release 20: one of the Video processing filters
  on and off at a scale that is not a whole number, and one integer `Scale` setting. The
  earlier releases were checked on the analog port and over direct video only, and a
  scaler without its filters went unnoticed until a user reported it (issue 6).

Run by hand on the CRT at one release or another: DOS text modes, Doom, Commander Keen
1 and 2 (EGA), SimCity 2000 and Panzer General (640x480x256), Steel Panthers, Indiana
Jones Desktop Adventures under Windows 3.1 (640x480 hi-colour), Scorched Earth 1.5 at
1024x768, Descent, Lemmings, Full Throttle, Day of the Tentacle, Alone in the Dark 1 and
2, BattleTech, Crusader: No Regret, Beneath a Steel Sky, and the demos Copper (per-line
raster tricks), Legend, Demoded and Second Reality, the last three with the Gravis
UltraSound as well. What each release was checked with is in
[CHANGELOG.md](../CHANGELOG.md). No release is run through every game, so reports are
welcome.

## What the tests have turned up in games

The video limits of the fork are in [DISPLAYS.md](DISPLAYS.md). What the tests have turned up
beyond them shows on the stock core as well:

- Aladdin stops with an XMS allocation error, the same on the stock core.
- Beneath a Steel Sky wanted `RAM Size` at 16 MB up to release 17 and ended in a fault
  otherwise. In release 18's launch test it played its intro, where release 17 had stopped
  with "Heap is corrupted" on the same set-up. It has not been played further.
- Apache page-faulted at startup on every z486 up to 20261025, stock included; since
  release 18 it reaches its menu. It has not been played further. One thing about it holds
  on every core, ao486 included: the game keeps a swap file of about 1.5 MB, and a reset or
  a change of core while it runs leaves that file's clusters lost on the disk image, because
  DOS never gets to close it. The 0MHz collection's image has about 5 MB free, room for
  three such losses. After that the game shows its title picture and stops with "ILLEGAL
  ADDRESS HAS CAUSED A PAGE FAULT". Leave the game through its own menu; what brings a full
  image back is freeing the lost clusters, the job of DOS's `CHKDSK /F`, which the image
  does not carry.

When a program misbehaves, `CPU Pipeline: Compatible` on the OSD's Hardware page is the
first thing to try; the page also has switches for the L1 cache and the x87. The CPU's
pipeline is new once more in z486 20261211, and so are its second-level cache and its queue
for video writes: if a program that ran on release 18 fails on 19, say so in an issue. On
the fork's side: two parts of the stock build are left out since release 18, upstream's
hardware debugger (`tools/z486-dbg`) and the framework's composite and S-Video encoder
(`vga_mode=svideo` or `cvbs` in MiSTer.ini, which needs a 15 kHz raster and an entry for
the core in `yc.txt`, and never had one for this core); RGB, component video and the TV
output are as before. The Gravis UltraSound has fixed resources and has not been tried
together with an SVGA game (see [GUS.md](GUS.md)).

## Test records

Newest first. The records of the releases before 17 are in the
[changelog](../CHANGELOG.md), each under its release.

### Release 23, `z486nv_20270101`

In simulation, on the release source: the fork's benches all pass, and upstream's own give
release 22's results. `tb_dot_pll_cfg` now also programs the 40 MHz setting (the only odd
divider) against the full reconfiguration IP and goes back to 35.9 MHz after it, both times
register for register as the IP.

On the release binary, without a display: the frame rate timed in every clock family (13h, 12h,
103h, 109h, 10Ch, 105h and 112h) within 3 % of the mode's rate, 800x600 at 60.3 Hz where
release 22 gave 54.1; the raster read back from the hardware in fourteen modes under a
direct-video ini, equal in every figure to release 22's.

On the VGA CRT, through a webcam: 800x600 with a test frame, every edge on the screen and the
picture steady; 132x25 and 132x60 text synced and filling the screen.

The launch test under the analog port's ini, 43 games started one after another and each
watched for up to 90 seconds (Wolfenstein 3D and Spear of Destiny are new in the list, and nine
games now get a key press where their first screen waits for one, so they end in the game):
every game ends as on release 22 or further on. Beneath a Steel Sky and Blues Brothers are
caught on black frames between scenes with the same sequence as on release 22; Alone in the
Dark 3 plays on. The games' disk images show no new lost clusters afterwards. A test build of
the same source that met the timing in every domain but one failed this test (Doom could not
read its disk, five games froze or stayed black), so the release binary itself went through it.

Not done with this release: the scaled HDMI picture (no capture device on the HDMI output), the
fork's DOS test programs, a 15 kHz TV, a scaler behind the analog port, the core without an
SDRAM module.

### Release 22, `z486nv_20261230`

In simulation, on the release source: the fork's benches all pass (`tb_vga_porch`,
`tb_vga_fixes`, `tb_dv_sink`, `tb_iobus_wait`, `tb_dot_pll_cfg`, `tb_gus`), and upstream's own
give the same results as on upstream's 20261228 source: the two video benches that Verilator
5.052 does not build (as at release 21), `tb_ddr3_guest_backend` stopping at its first test (the
bench predates the 64-byte lines), the rest passing. `tb_gus` now runs the card with ao486's
SDRAM controller against a model of the module's chip with the board's delays: zero errors in
every read-back, poke and peek and DMA test, with the card idle and with fourteen voices playing,
the chip clock at its rate, no request waiting longer than 7 clocks of 45 MHz, the refresh in
time (see [GUS.md](GUS.md)). A new bench for the line fetcher in the 320-wide modes,
`tb_svga_linebuf_dotdiv`, checks the colour at every pixel enable of a line: 0 wrong after the
fix, 638 of 640 pixels one off before it, the plain 640-pixel line unchanged.

On the release binary, without a display: the frame rate timed in every clock family (13h, 12h,
103h, 105h and 112h) within 3 % of the mode's rate, where a PLL stuck at its power-up output would
be 12 to 62 % off; the fork's DOS test programs in one batch of 21 runs without a mismatch, among
them the Gravis UltraSound's memory through its DRAM port, by DMA both ways and beside a VBE mode,
the last at 79 to 84 % of release 21's rounds, as on the test builds with the card's memory in the
DDR3; the raster read back from the hardware in fourteen modes under a direct-video ini, equal in
every figure to release 21's and to release 18's table; the scaler's frame header in all three
buffers.

On the direct-video output, through a capture card: `EDGECOLS` (four one-pixel lines at each
side) in 10Eh and 10Dh shows four evenly spaced lines at both edges, where the test build
without the fix showed three at the left and the last column spilling over; `EDGECOLS 10E Z`
(register 16h set to 0) shows the top row six capture lines high, where the test build showed
three.

Over HDMI with the default ini: the scaler's filters change the picture as on release 20 (the
same test picture with and without a filter, the same figures).

Second Reality with the Gravis UltraSound, recorded through the capture card from the setup
screen to the end, against a recording of ao486 MiSTer: the opening song in pieces of 60 ms, all
1,191 that could be measured clearly on the same video frame; no click or thump anywhere in the
14 minutes (the test builds whose sound-card clock had failed timing in the fitter had them).

The launch test under the analog port's ini, 41 games started one after another and each
watched for up to 90 seconds: 37 end as on release 21; Beneath a Steel Sky (both versions) and
BattleTech: The Crescent Hawk's Revenge start again; Alone in the Dark 3 was caught on a black
frame between two scenes, and started again on its own it played on for four minutes.

On the first test build of the upstream merge, Quake's `timedemo demo1`: 16.9 frames a second
(release 21: 15.5).

Not done with this release: a 15 kHz TV, a scaler behind the analog port, the core without an
SDRAM module.

### Release 21, `z486nv_20261223`

Two titles of the launch list stop on this release: Beneath a Steel Sky, both versions, ends at
start with its DOS extender's report of a general protection fault, and BattleTech: The Crescent
Hawk's Revenge ends on a black screen. Upstream's stock core of 20261222 does the same: the same
fault with the same register values, and a black screen. On release 20, whose CPU is upstream's
of 20261211, both start.

In simulation, on the merged source: the fork's benches for the picture window of each mode
(`tb_vga_porch`), the VGA corrections of release 18 (`tb_vga_fixes`), what a direct-video device
receives (`tb_dv_sink`, the same figures as release 20), the PLL's reconfiguration
(`tb_dot_pll_cfg`), the wait line of the I/O adapter (`tb_iobus_wait`) and the Gravis UltraSound
at 85 and at 45 MHz (`tb_gus`); and upstream's own benches, among them the memory system with
the two clocks, the VGA's first dot and its corner cases, the sound DSP and the PS/2 ports. Two
of upstream's video benches do not build under Verilator 5.052, which rejects a line in the
benches' own text.

On the release binary, without a display: the frame rate timed in every clock family (70.7,
59.1, 53.9, 60.2 and 60.4 Hz in 13h, 12h, 103h, 105h and 112h); the fork's DOS test programs in
one batch of 21 runs without a mismatch, 17 outputs the same as release 20's byte for byte and
the four runs of the Gravis UltraSound beside a VBE mode at about 60 % of release 20's rounds,
no errors (see [GUS.md](GUS.md)); the raster read back from the hardware in fourteen modes under
a direct-video ini, equal to release 18's table in every figure (in a second run; the first
read the 40-column text mode before the measurement had followed the mode change); the launch
test over 41 games against release 20's run, 38 ending in the same kind of screen and the same
picture size and the three above different; Quake's `timedemo demo1`, 15.5 frames a second
against release 20's 11.0.

On the first build of the same source (another fitter seed): the same 21 runs and raster table,
the launch test with the same three titles different (and one caught at a scene change), Second Reality with
the Gravis UltraSound from its first screen to the end scroller, listened to, and the picture
looked at on the VGA CRT and on an HDMI display. Not looked at with this release: the 15 kHz TV
output on a TV, a scaler behind the analog port.

### Release 20, `z486nv_20261213`

The change is two lines of the project file, and no source file that the simulation benches
cover differs from release 19's, so the benches were not run again.

On the release binary, without a display: the frame rate timed in every clock family, to see
that the pixel clock runs at its rate with the counter pinned (69.4, 59.8, 54.1, 61.4 and
59.0 Hz in 13h, 12h, 103h, 105h and 112h); the fork's DOS test programs in one batch of 21
runs without a mismatch, 17 outputs the same as release 19's byte for byte and the four runs
of the Gravis UltraSound with a VBE mode differing only in their throughput counters, as
between any two runs; the raster read back from the hardware in fourteen modes under a
direct-video ini, equal to release 18's table in every figure; and the scaler's frame
header read from the memory, which shows three buffers in use where release 19's binary
shows one.

On the HDMI output, through a capture card: a test picture of 640x480 with rulers of single
columns, which the scaler enlarges by 2.25 to 1440x1080, captured once with no filter and
once with `Interpolation (Soft)`. On the release binary the two frames differ: without the
filter the ruler's columns are 2, 2, 3 and 2 pixels wide, with it they are even and their
edges interpolated. On release 19's binary the two frames are identical, with the uneven
columns both times. With `Scale` at `V-Integer` the picture is 1280x960 in the 1920x1080
frame and every column 2 pixels wide. The owner had looked at the filters on an HDMI display
with the first build of this change (the same source without the pinned counter, another
fitter seed) and found them working.

The launch test over 41 games, each with a camera shot of the VGA CRT on the analog port
and its end screen compared with release 19's: all 41 end in the same kind of screen and
the same picture size. Of the sixteen that hold still in both runs, twelve are the same
frame and four differ by less than one part in 255. Every CRT shot is a whole and steady
picture.

Not done: Second Reality, and a look at the HDMI picture in motion; a 15 kHz TV and a
scaler were not connected.

### Release 19, `z486nv_20261211`

In the launch test, 42 games against release 18's run of the same list, 41 ended as they
did there. The 42nd, Apache, stopped with a page fault after its title picture, and the
test itself was the cause: the game's DOS extender keeps a swap file of about 1.5 MB, each
launch run resets the machine while the game is at its menu, DOS never closes the file,
and its clusters stay behind on the disk image, lost. The runs for release 18 and for this
release's test build left three such chains; the fourth run found the image full, and
without its swap file the game reads back a page that was never written. Release 18's
binary, the stock core of 20261211 and ao486 stop with the same text and the same register
values on that image; with the lost clusters freed in a copy the game reaches its menu on
all of them and on the release binary. The stock core's hardware debugger showed where the
page went wrong.

How it was checked: in simulation, the fork's benches on the merged source: the picture window
of each mode (`tb_vga_porch`), the five VGA corrections of release 18 (`tb_vga_fixes`), what a
direct-video device receives (`tb_dv_sink`), the PLL's reconfiguration (`tb_dot_pll_cfg`), the
audio mix (`tb_audio_mix`), the Gravis UltraSound (`tb_gus`) and the new bench for its wait
line in the I/O adapter (`tb_iobus_wait`). On the release binary, with upstream's new
`boot0.rom`: the frame rate timed in every clock family, to see that the pixel clock runs at
its rate (70.6, 60.2, 54.6, 60.2 and 59.5 Hz in 13h, 12h, 103h, 105h and 112h); the fork's DOS
test programs in one batch of 21 runs without a mismatch (the VGA corner cases, the banked
video memory, the Gravis UltraSound's memory, DMA and read-back tests alone and with a VBE
mode running, and the register dumps of six VBE modes, the same as release 18's byte for
byte); the launch test over 42 games, each with a camera shot of the VGA CRT and its end
screen compared with release 18's, every shot a whole and steady picture; and Second Reality
from its first screen to the end scroller twice, with the Sound Blaster Pro and with the
Gravis UltraSound, the second listened to as well. Apache on the repaired copy of its image
was started twice on the release binary: once it reached its menu, once its intro froze at
the publisher's logo, which the two starts on the stock core did not do. One freeze, not
seen again and not explained. Then, still on the release binary, over direct video through
an HDMI-to-VGA adapter to the same CRT: the raster read back from the hardware in fourteen
modes, equal to release 18's table in every figure; the test frame photographed on the CRT
in 320x200, in 640x480 with 8, 16 and 24 bit, in 800x600 and in 1024x768, complete at all
four edges each time; and twelve of the 42 games started with a camera shot each, all as on
the analog port. On the test build of the evening before
(the same source, another fitter seed): screenshots of mode 13h and of five VBE modes
(640x480 in 8, 16 and 24 bit, 800x600, 1024x768 in 16 bit) equal to release 18's pixel for
pixel; the launch test twice, with the old and with the new `boot0.rom`, 42 of 42 as on
release 18 both times; the 21 runs, and the same 21 on release 18's binary as a control. Not
looked at with this release: a scaler behind the analog port or the adapter, and the 15 kHz
TV output on a TV; Windows NT 4.0 was not tried.

### Release 18, `z486nv_20261209`

How it was checked: in simulation, with a self-checking bench for each change: the picture window
of each mode with the register values the BIOS leaves behind (`tb_vga_porch`, 16 cases), the
five VGA corrections (`tb_vga_fixes`), what a direct-video device receives against what MiSTer
tells it, with 800x600's blanking and vertical timing among the cases (`tb_dv_sink`), the
PLL's reconfiguration against Intel's full core (`tb_dot_pll_cfg`) and the audio mix
(`tb_audio_mix`). On the release binary: the raster read back from the hardware in fourteen
modes and compared with a table; the frame rate timed in every clock family, to see that the
pixel clock runs at its rate; the test frame with its ruler lines complete at all four edges
in 800x600 and in the 24-bit mode, on a VGA CRT on the analog port and behind an HDMI-to-VGA
adapter with a RetroTINK 6X; the VGA corner-case program and the Gravis UltraSound's read-back
test clean; and the launch test over 42 games, each with a camera shot of the CRT and its end
screen compared with release 17's: 40 the same kind of screen, two better (Apache, Beneath a
Steel Sky), none worse. On the test build of the evening before, the same frame in 320x200,
320x240, 640x400, 640x480 and 1024x768 on both displays. Not on this binary: Audio Boost was
measured on the test build of 2026-11-24, which has the same audio code; the 15 kHz TV output
was not looked at on a TV; and no scaler that reads MiSTer's direct-video metadata was at hand.

### Release 17, `z486nv_20261118`

How it was checked: by a self-checking simulation of each BIOS mode, and on the
release binary by comparing HDMI screenshots with release 16 pixel for pixel in every
mode class, by measuring the picture's place on a VGA CRT with a camera, and by the
automatic boot check over 28 titles, each with a camera shot of the CRT and its end
screen compared with release 16's (all 42 on the first build of the fix). The fault of
issue #2 itself does not show on the test monitor. The database was tried with
Downloader 2.4 against a scratch folder: a first install, an update that replaces the
core, and both again under a user's own download filter.
