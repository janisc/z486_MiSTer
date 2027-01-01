# Changelog

What each release of the native VGA output fork changed, newest first. How things are
now is in the [README](README.md); every build, the releases included, is described
with its commit, its timing and its test notes in [builds/BUILDS.md](builds/BUILDS.md).
Releases are tagged `z486nv_<date>`. From 9b on the binaries are attached to the
[Releases page](../../releases); all of them are in [`builds/`](builds/BUILDS.md),
where the table at the top says which folder holds which release.

The entries from release 17 on are lists. Their full accounts are in the documents under
[docs/](docs/README.md), which each entry names. Those of releases 14 to 16 are the README's
own text from the time each was the current release, and those of releases 1 to 13 are short
summaries of the rows in `builds/BUILDS.md`, with what the README said about them at the time.

## Release 23, `z486nv_20270101` (2027-01-01)

Built on z486 20261228.

- **800x600 at 60 Hz (issue #7):** the VGA BIOS selects ET4000 clock index 4 for 800x600 (VBE
  102h, 103h, 113h, 114h) and the 132-column text modes, and its 800x600 tables are VESA's 60 Hz
  timing. The core gave index 4 the same 35.9 MHz as every index from 3 up, so 800x600 ran at
  54.1 Hz and 34.0 kHz. Index 4 is 40 MHz now, as on ET4000 boards (index 3 and up stay at 35.9):
  800x600 runs at 60.3 Hz and 37.9 kHz on the analog port and over direct video.
- **The 132-column text modes** run at 31.1 kHz on the same clock, where they were at 27.9 kHz,
  and a VGA monitor shows them. The interlaced 1280x1024 modes move to 40 MHz with them and stay
  below what a CRT shows.
- **Not changed:** the CPU, the settings, the boot ROMs, the other modes' timing and the
  picture's place in every mode. 96 % of the chip used, as in release 22.

More: [docs/DOT_CLOCK.md](docs/DOT_CLOCK.md) has the clock settings. How the release was checked
is in [docs/TESTING.md](docs/TESTING.md).

## Release 22, `z486nv_20261230` (2026-12-30)

Built on z486 20261228.

- **A faster CPU again, from upstream:** an eight-stage pipeline with macro-fusion, 64-byte cache
  lines and a compact microcoded x87. Upstream's figures against 20261222: Quake 18.2 frames a
  second (16.8), Doom 54.5 (48.6), 3DBench 132.8 (106.2), PC Player Bench 26.3 (23.5), Norton
  SysInfo 388.6 (325.6).
- **The core needs no SDRAM module:** upstream moved the main memory into the DE10-Nano's own
  DDR3. Tried here only with a module fitted.
- **Upstream's fixes:** the Sound Blaster fault of 20261222 is gone, so Beneath a Steel Sky (both
  versions) and BattleTech: The Crescent Hawk's Revenge start again, as they did up to release 20.
- **The Gravis UltraSound's sample memory is the SDRAM module, as on ao486:** the module the main
  memory left, with ao486's controller, so the card no longer shares the DDR3 with the CPU.
  **The card now needs the module;** without one its menu line is hidden. Second Reality's
  opening song plays frame for frame as on ao486 MiSTer. Port accesses take longer than in
  release 21 (sample uploads, about a fifth fewer per second), the same with every memory path
  tried on the new CPU.
- **Two native-picture fixes from flynnsbit's fork:** 10Dh and 10Eh (320x200 with 15 and 16
  bits) showed the picture one pixel to the left, the first column missing; a vertical blanking
  end of 0 in CRTC register 16h blanked the picture's first line.
- **For developers:** compile-time switches leave out the Gravis UltraSound, the TV output or the
  native SVGA picture; a new test program, `EDGECOLS` ([tests/programs](tests/programs/README.md)).
- **Not changed:** the settings, the boot ROMs (upstream's of 20261211), the picture's timing and
  place on every output. The chip is 96 % full (release 21: 91 %).

More: [docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md) has the memory move, the two fixes and the
switches, [docs/GUS.md](docs/GUS.md) the card's memory. How the release was checked is in
[docs/TESTING.md](docs/TESTING.md).

## Release 21, `z486nv_20261223` (2026-12-23)

Built on z486 20261222.

- **A much faster CPU, from upstream:** 90 MHz for the CPU and the memory paths, 45 MHz for the
  rest of the system, as two clocks; 16 KB first-level caches for code and for data; a pipelined
  x87; a 4K-entry branch predictor; protection checks in block RAM. Upstream's figures against
  20261211: Quake +43.6 %, Norton SysInfo +37.6 %, 3DBench +23.2 %, Doom +14.6 %, PC Player
  Bench +13.5 %.
- **Upstream's fixes:** TopBench's CPU detection (late-486 CPUID), Tyrian's joystick drift
  (ISA pacing on port 201h), the Sound Blaster detection of the Titus games, the PS/2 port 64h
  status and keyboard timing (Blood).
- **Release 18's VGA corrections and the Audio Boost fix are upstream's now:** nand2mario
  merged our pull requests #134, #135 and #136 on 2026-12-20.
- **The fork's parts on the new clocks:** the native picture keeps its raster on the 90 MHz
  clock, where upstream moves its own to 45 MHz, so 1024x768 and the 24-bit mode stay native on
  the analog port and over direct video. The Gravis UltraSound moves to the 45 MHz side with the
  other sound devices.
- **Not changed:** the picture's timing and place on every output, the settings, the boot ROMs.

More: [docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md) has the two clocks, [docs/GUS.md](docs/GUS.md)
the UltraSound on 45 MHz, [docs/DOT_CLOCK.md](docs/DOT_CLOCK.md) the renderer on 90 MHz. How the
release was checked is in [docs/TESTING.md](docs/TESTING.md).

## Release 20, `z486nv_20261213` (2026-12-13)

Built on z486 20261211, as release 19. The HDMI output's turn.

- **The HDMI scaler's filters work (issue #6):** the filters of the Video processing menu
  had no effect on this core, and a picture scaled by anything but a whole number had uneven
  pixels. The fork had kept a build switch that leaves every filter but nearest neighbour
  out of the framework's scaler; upstream dropped that switch in 20261006, and it is gone
  here too.
- **The scaler buffers three frames,** as on other cores. With the switch it ran on one.
- **Everything else is release 19's:** the analog output, direct video, the TV output, the
  Gravis UltraSound and the CPU. Nothing in the settings resets, and the boot ROMs are the
  same.
- **The documentation is reorganised:** the README is for users and a third as long; how
  things work and how each release is tested are in [docs/](docs/README.md).
- **The DOS test programs are in the repository:** 26 small programs that were used to
  check the video output and the Gravis UltraSound, with their sources and a build script.
  Most run on any PC with a VGA ([tests/programs](tests/programs/README.md)).

More: for developers, the pixel clock's output counter is now held in its place by the
project file ([docs/DOT_CLOCK.md](docs/DOT_CLOCK.md), "Lessons"). How the release was
checked is in [docs/TESTING.md](docs/TESTING.md#release-20-z486nv_20261213).

## Release 19, `z486nv_20261211` (2026-12-11, published 2026-12-12)

Built on z486 20261211: upstream's new CPU under the fork's video and sound.

- **A faster CPU again, from upstream:** a six-stage pipeline, a 32 KB second-level cache, a
  queue for writes to the video memory, and the x87 on the FPGA's DSP blocks. Upstream's
  figures at 85 MHz against 20261207: Quake +23 %, 3DBench +17 %, PC Player Bench +11 %,
  Doom +10 %; Norton SysInfo is 6 % lower.
- **Upstream's fixes:** Command & Conquer (task-gate faults under DOS/4GW), FastDoom with
  `-vsync`, Windows 95 stability, a hang when `SYSCTL` changed the CPU speed under DOS,
  ISA-like timing on the FM ports, and Windows NT 4.0 boots, in upstream's words "initial
  support; expect some instability". NT was not tried on the fork.
- **Three settings go back to their defaults, once:** `Border` is `No`, `FM mode` is `OPL3`
  and `CPU Speed` is `Full` until you set them again in the OSD and save; the same holds for
  the settings file of a single game. Upstream moved the three to where ao486 keeps them, so
  that a settings file written for ao486 means the same here. Everything else stays as saved.
- **The boot ROM:** take `boot0.rom` and `boot1.rom` from upstream's 20261211 release, as
  for the stock core.
- **The chip is full again,** 98 % where release 18 had come down to 93 %. Upstream's
  hardware debugger (`z486-dbg`) and the composite and S-Video encoder (`vga_mode=svideo`
  or `cvbs`) stay left out.
- **Nothing moves on the screen:** the modes, the raster and the picture's place are
  release 18's, on the analog port, over direct video and through the scaler. The TV output
  and the Gravis UltraSound are as before.
- **Three of release 18's fixes are in ao486 now:** the first picture dot of 800x600, the
  three register corrections in the VGA block and the Audio Boost fix
  ([#257](https://github.com/MiSTer-devel/ao486_MiSTer/pull/257),
  [#258](https://github.com/MiSTer-devel/ao486_MiSTer/pull/258),
  [#259](https://github.com/MiSTer-devel/ao486_MiSTer/pull/259)). At z486 they are open
  ([#134](https://github.com/nand2mario/z486_MiSTer/pull/134),
  [#135](https://github.com/nand2mario/z486_MiSTer/pull/135),
  [#136](https://github.com/nand2mario/z486_MiSTer/pull/136)).

More: what the fork had to carry over at the merge is in
[docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md). How the release was checked, with the launch
test and what happened to Apache in it, is in
[docs/TESTING.md](docs/TESTING.md#release-19-z486nv_20261211).

## Release 18, `z486nv_20261209` (2026-12-09)

Built on z486 20261207. Mostly about what a monitor or a scaler receives.

- **A faster CPU, from upstream:** one wide micro-op pipeline and branch prediction.
  Upstream's figures at 85 MHz against 20261025: 3DBench +21 %, Doom +10 %, Quake +13 %,
  Norton SysInfo +56 %. In the launch test two games did better than on release 17: Apache
  starts, and Beneath a Steel Sky plays its intro.
- **Every mode on the VESA and IBM position (issue #3):** every picture sat a character
  early against the sync, and a scaler that takes a fixed window after the sync cut the left
  edge. On a CRT, text and the 640-dot modes sit about 3 mm further right than with release
  17, mode 13h and the EGA and CGA 320x200 games twice that; the monitor's horizontal
  position may want one touch, and a scaler its crop set once more.
- **800x600 is complete:** its first column was black on the analog port and over direct
  video, and over direct video its last line was missing.
- **1024x768 over direct video:** since release 14 an HDMI-to-VGA adapter gave a VGA monitor
  no picture in this mode and a scaler a noisy one.
- **Audio Boost does what its name says:** at 2x or 4x some games got quieter and their loud
  passages cracked. The same scene now gains 6 dB at 2x and 12 dB at 4x.
- **Five small corrections in the VGA block,** found by reading the code against the
  standard or taken from ao486. `tests/programs/vga3.asm` is a DOS program that shows three
  of them on any PC.
- **Room on the chip:** the core fills 93 % of the FPGA instead of 98. Upstream's new
  hardware debugger (`z486-dbg`) and the composite and S-Video encoder are left out all the
  same.
- **Not changed:** the picture through the HDMI scaler, the TV output, the settings. The
  boot ROMs are those of upstream's 20261207 release.
- **Issue #2, from release 17:** the reporter's monitor shows every colour with release 17.

More: [docs/PICTURE_POSITION.md](docs/PICTURE_POSITION.md) has the position, 800x600 and
1024x768; [docs/AUDIO_BOOST.md](docs/AUDIO_BOOST.md) the cause and the measurements;
[docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md) the five corrections;
[docs/DOT_CLOCK.md](docs/DOT_CLOCK.md) how the room was found. How the release was checked
is in [docs/TESTING.md](docs/TESTING.md#release-18-z486nv_20261209).

## Release 17, `z486nv_20261118` (2026-11-18)

Built on z486 20261025.

- **The picture's place against the sync pulse (issue #2):** in the 320-pixel EGA and CGA
  modes and in 40-column text the core left 0.68 us after the horizontal sync, where a real
  card leaves 1.27 us. A monitor that sets its black level in that gap could dim or lose
  whole colours (Jill of the Jungle in EGA without its blue). Every mode now starts where
  IBM's register sets put it.
- **On a CRT** every mode sits about 3 mm further right than before, the 320-pixel EGA and
  CGA modes twice that, so the monitor's horizontal position may want one touch. EGA 320x200
  games now line up with mode 13h games. The picture through the HDMI scaler and the TV
  output are unchanged, and nothing in the settings resets.
- **update_all and the MiSTer Downloader can install the core** and keep it current,
  through a database of the fork's own on branch `db`. The README's FAQ says how.
- **The README was reorganised,** and the history of the releases moved into this file.

More: [docs/PICTURE_POSITION.md](docs/PICTURE_POSITION.md) has the full account. How the
release was checked is in [docs/TESTING.md](docs/TESTING.md#release-17-z486nv_20261118).

## Release 16, `z486nv_20261027` (2026-10-27)

Built on z486 20261025.

One line, in the Gravis UltraSound. A DMA transfer from the card's memory to the PC
(the direction a program uses to read samples back; uploads go the other way and were
always right) came back garbled, every value repeated about six times and the stream
behind. The card model raised its read request for the whole of its clock slot
instead of once at the slot's edge, as the write side already did, so it answered each
request several times over. The fix is xolod79's, from ao486 (ao486_MiSTer PR #237);
the fork's GUS is otherwise unchanged. A read-back test (4 KB written through the
card's memory port, fetched back by DMA, compared) goes from 4,081 bytes wrong of
4,096 to none. Everything else is release 15: the same z486 20261025 underneath, the
same video path, nothing in the settings resets.

## Release 15, `z486nv_20261026` (2026-10-26)

Built on z486 20261025.

Two things. The cut dot of release 14: the window that gates the picture opened one
dot after the pixels in every mode but 24-bit colour, so the first pixel column was
missing and the last column black, on the analog port, the TV and HDMI alike (in
text: one-pixel left stems on M, P and R in the first column). The blanking is back
with its pixels, measured column by column in text, 13h, 640x480, 24-bit and
1024x768. And z486 20261025 underneath, all of it upstream's work: a shared folder
with DOS through MISTERFS (`/media/fat/games/Z486/shared` as a DOS drive: the
current ao486 `MISTERFS.EXE` on the DOS disk, `X=CE00-CFFF` on the EMM386 line,
`MISTERFS E /Q`; MiSTer main 20260823 or newer), four lower CPU speeds in the OSD (6,
5, 4 and 3 MHz-equivalent) for speed-sensitive software, and fixes for Might and Magic
II's speaker music, Fistfight's false "INI file corrupt" error, Dragonsphere's intro
music, Discworld II's movie-audio clicks and the x87's rounding status bit. Nothing
in the settings resets.

How it was checked: release 15 added the probe that would have caught release 14's cut
dot (a line of block characters and a pixel ruler, measured column by column on the
capture in every mode class) and was spot-checked by hand; the game list was not run,
so reports are welcome.

## Release 14, `z486nv_20261014` (2026-10-14)

Built on z486 20261012.

Until release 13 the picture was timed by the core's single 85 MHz clock, with a
counter standing in for each mode's pixel clock: a 25.175 MHz pixel lasted three
clocks or four, 3.376 on average. That was the simpler way to build it, and it had
its merits: one clock domain, nothing to reprogram, and for the modes most games use
a CRT does not show a 12 ns wobble on a 40 ns pixel. It stopped being good enough in
two places. Scalers that take the raw raster over HDMI (direct video) are told the
pixel rate as a whole number of clocks, so a 640-pixel mode came out 540 pixels wide
on a RetroTINK-4K, with a blank band. And in the high-resolution and high-colour
modes, where a pixel is only one or two clocks long, the approximation showed as
uneven pixel widths. With what the earlier releases had taught, the proper way got
another go: a reconfigurable PLL generates the real pixel clock of every mode, the
renderer follows it, and the output stage puts every pixel edge on that clock. What
it changes for you: direct-video scalers get a standard timing at the true pixel
clock with the repetition count at 1, so a RetroTINK-4K samples the picture pixel
for pixel (none was at hand here; the owner of a RetroTINK-4K Pro who had reported
the blank band confirmed on release 14 that it is gone, issue #1); the analog port
is exact in every mode, where the old step
was 30 % of a pixel in the 320- and 640-wide modes, 42 % at 800x600, 76 % at 1024x768
and 89 % in 24-bit colour; the TV output is cut from the same exact raster. The
trade-offs, said plainly: it is a big change to the video path, so there may be bugs
the tests did not reach, and an issue with the mode and a photo is the best help;
and the clock reprogramming costs about a thousand logic cells, so the core is at
98 % of the chip with no idea yet of how to make that smaller.
[docs/DOT_CLOCK.md](docs/DOT_CLOCK.md) has the engineering. Release 14 itself shipped
with a one-dot cut at the left of every line in all modes but 24-bit (a slip in its
24-bit fix, not the clock); release 15 corrects it, see its entry above.

Besides the pixel clock, a 24-bit fix: the picture sat one pixel to the right of its
window and the last column was black, since release 7.

How it was checked: with the fork's own test programs in every mode on a VGA CRT, a 15
kHz TV and an HDMI-to-VGA adapter, not through the game list; it still shipped a
one-dot cut that the owner's eye caught in FastDoom's startup text.

## Release 13, `z486nv_20261013` (2026-10-13)

Built on z486 20261012.

Everything new in it was upstream's work. The CPU gained real x87 transcendentals
(FSINCOS, FPREM1, FXTRACT and FYL2XP1 were no-ops before), FST ST(i), FFREEP and FBLD,
hardware breakpoints, a faster memory path and a set of game fixes (SHLD/SHRD with
16-bit operands, the TSS access flag, MOV to the debug registers, the AC flag on
interrupt entry). Around it: critical-word-first SDRAM bursts, one-cycle chain-4 dword
writes to the VGA, the SVGA linear framebuffer at 248 MB where UniVBE looks for it,
coprocessor errors on IRQ 13 with IGNNE# at port F0h (made for Wolfenstein 3D's FPU
check under EMM386), no CMOS coprocessor with the x87 switched off, and two more
joystick types (CH Flightstick Pro, Thrustmaster FCS).

Four settings read differently after this release, because their bits moved or changed
meaning: `Analog output`, the `TV` options and `Gravis UltraSound` come back at their
defaults (VGA 31 kHz, GUS off), and `Border` is off by default now, so a saved `No`
shows as `Yes` once; set them again, the rest of `Z486.CFG` is kept.

The settings moved because the fork's own OSD options went to the top of the status
word (bits 117 to 127): upstream's wider `Joystick Type` had taken the bits of `TV
H-position`.

How it was checked: an automatic boot check instead of the game list: a script loads
launcher after launcher from a 349-title collection and photographs the screen until
it holds still. Of the first 37, all started except Aladdin (an XMS allocation error,
the same on the stock core) and Apache (its disk image had its drivers commented out;
with that repaired it page-faults on every z486, stock included, while ao486 runs it,
a matter for upstream). The usual list of games was then launched by hand on the
release binary.

## Release 12, `z486nv_20261007` (2026-10-07)

Built on z486 20261006.

Release 11 on a new upstream version, nothing changed in the fork's own parts. From
upstream: a CPU with protection and fault fixes for Windows 95 and games, XADD,
CMPXCHG, INVD and WBINVD and Intel's DIV flags; a `Scale` option for the HDMI scaler;
fast IDE reads; the RTC's CMOS shadow registers kept over a core reset. New on the OSD
with this version: the Hardware page's switches for the CPU's fast paths, L1 cache and
x87 (`CPU Pipeline: Compatible` is the one to try when a program misbehaves) and the
`RAM Size` order that gives a fresh configuration 64 MB.

How it was checked: spot checks rather than a run through the list: Alone in the Dark
2, Crusader: No Regret and Second Reality with the Sound Blaster run now, Beneath a
Steel Sky with `RAM Size` at 16 MB, and the titles tried from the list ran as before.
Beneath a Steel Sky wants `RAM Size` at 16 MB; with more memory it ended in a General
Protection Fault, a matter noted in upstream's release notes.

## Release 11, `z486nv_20261004` (2026-10-04, published 2026-10-06)

Built on z486 20261003.

Release 10 on a new upstream version (a new CPU with a faster integer pipeline and
x87; smaller DMA, PIT and joystick logic), `Fill` for the SVGA framebuffer modes on
the TV output, and the Gravis UltraSound, experimental and off by default: xolod79's
GF1 model with its sample memory in the HPS DDR3, at 240h, IRQ 7 and DMA 7 with 1 MB
([docs/GUS.md](docs/GUS.md)).

How it was checked: the regression list was run again: Doom, Descent, Lemmings, Full
Throttle, Day of the Tentacle, Commander Keen 2, Alone in the Dark, BattleTech,
SimCity 2000, Copper, Legend, Demoded and Indiana Jones Desktop Adventures run; with
the Gravis UltraSound, Second Reality, Legend and Demoded.

## Release 10, `z486nv_20260918` (2026-09-18)

Built on z486 20260831, like every release before it.

The 15 kHz TV output on the analog port: the OSD's `Analog output` with `VGA 31kHz`
(the default) and `TV 15kHz`, and in TV mode `TV frame rate`, `TV picture`, `TV
H-position`, `TV V-position` and `TV hi-res modes`. The scan-doubled modes come out as
true 240p, the 70 Hz modes are padded to 60 Hz frames, `Fill` repeats every fifth
line, modes a TV cannot show get a self-timed dark green raster, and HDMI keeps the 31
kHz picture.

## Release 9b, `z486nv_20260913b` (2026-09-13)

`sys/ascal.vhd` synced to upstream Template_MiSTer, where the scaler's output state is
reset at every vertical sync. Before, the HDMI picture could stay black with the OSD
still drawn after a run of video-mode changes, until the core was loaded again.

## Release 9, `z486nv_20260913` (2026-09-13)

24-bit colour: the pixel phase restarts at the first dot of every line (static zigzag
edges and wavy text in 640x480x24 on the CRT). The ET4000's clock index 2 is 65 MHz in
the framebuffer modes, so 1024x768 in 8, 15 and 16 bit runs at 48.4 kHz and 60 Hz on
the CRT; the planar 16-colour modes keep 32.5 MHz. The line buffer's read path fixed
for one-clock pixels (spikes at 1024x768), and the HDMI framebuffer width for 24-bit
colour taken from the line stride.

## Release 8, `z486nv_20260911` (2026-09-11)

The analog port is always native: the OSD's `VGA Output` and `VSync` options are gone,
and MiSTer.ini's `vga_scaler`, `vsync_adjust` and `direct_video` cover the exceptions.
A HiColor RAMDAC with the command register the BIOS and the drivers program, so the
`16/24bit mode` and `16bit format` options are gone too, and the pel mask is applied.
Port 3CB's bank bit for the second megabyte, with the card still an ET4000AX to
probes; 320x200 hi-colour shown natively; the display start latched at the vertical
retrace.

## Release 7, `z486nv_20260910b` (2026-09-10)

Native output of the 24-bit framebuffer mode (mode 112h: one byte per dot, three dots
per pixel, a tripled dot clock for a 31.5 kHz line), so the analog port never hands
over to the scaler. Horizontal retrace registers take effect at the next line, so
Copper's per-line hsync wobble no longer drops the sync.

## Release 6, `z486nv_20260910` (2026-09-10)

Native output of the 15- and 16-bit hi-colour framebuffer modes.

## Release 5, `z486nv_20260909c` (2026-09-09)

Writes to port 3CB ignored. Release 4 latched them into the ET4000's segment bits, and
since the VGA BIOS rewrites 3CB on every mode set, all CPU accesses to the SVGA
framebuffer landed 3 MB above the picture: 640x480x256 games stayed black.

## Release 4, `z486nv_20260909b` (2026-09-09)

ET4000AX chip identification through port 3CB, so UniVBE 5.3a and 6.7 install with VBE
2.0. Broken for SVGA framebuffer programs, see release 5.

## Release 3, `z486nv_20260909` (2026-09-09)

Native output of the 8-bit SVGA framebuffer modes (640x480x256 and the like), and the
build date `nv-yymmdd` in the OSD.

## Release 2, `z486nv_20260902b` (2026-09-02)

Release 1 with a fixed pixel delay that moves the picture towards where a real card
has it (two characters in the 8-dot modes, three in text), and the first README.

## Release 1, `z486nv_20260902` (2026-09-02)

Native output of the standard VGA modes on the analog port, as an OSD option beside
the scaler, with the horizontal sync locked to the line and the real sync polarity.
The picture sat about two characters left of a real card's.
