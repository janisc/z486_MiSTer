# z486_MiSTer, native VGA output fork

This is a fork of [nand2mario/z486_MiSTer](https://github.com/nand2mario/z486_MiSTer).
The changes were written by an AI (Claude); the goals came from the repository owner,
who tested every build on real hardware. It changes what the MiSTer analog output
carries: the core's own raster instead of the scaler's fixed-mode picture, for two
kinds of display.

- **A VGA CRT monitor** gets 31.5 kHz lines at each mode's real refresh rate, the real
  dot clocks, the sync polarity a VGA card uses, and the picture placed after hsync
  where a real card puts it, so one monitor adjustment fits every DOS mode. The SVGA
  framebuffer modes (256-colour, 15/16-bit and 24-bit) are rendered natively as well,
  up to 1024x768, so the analog port never hands over to the scaler.
- **A 15 kHz TV or arcade monitor** gets a real 15 kHz raster (`Analog output: TV 15kHz`
  in the OSD): the scan-doubled 320x200 and 320x240 modes come out
  as true 240p, text and the 640-wide modes as every other row or as two interlaced
  fields, the 70 Hz modes padded to 60 Hz for sets that lock to 60 only, with the
  picture size and position adjustable from the OSD. Modes the set cannot show are
  blanked rather than sent.

HDMI works as on every core in both cases and shows the same picture through the
scaler. The raster is timed by a real pixel clock from a reconfigurable PLL, so both
outputs and direct video get exact pixel timing in every mode. The quick start below
has the setup for each display, the FAQ what works and what does not.

The core also carries, as an experiment and off by default, a
**Gravis UltraSound**: xolod79's GF1 model from ao486 with its sample memory in the
HPS DDR3, since z486 keeps its main memory in the SDRAM. The FAQ has the settings
and [docs/GUS.md](docs/GUS.md) the how.

## Quick start

Copy `z486nv_<date>.rbf` from the [Releases page](../../releases) to
`/media/fat/_Computer`. The boot ROMs, the disk images, the SDRAM module and the MiSTer
main version are the stock core's (the upstream README at the end has them). Then, by
display:

| Display | MiSTer.ini | OSD |
|---|---|---|
| VGA monitor on the analog port | `composite_sync=0` | nothing to set |
| 15 kHz TV or arcade monitor on the analog port | `composite_sync=1` if the set wants its sync on one line, as SCART sets do | Audio & Video: `Analog output` to `TV 15kHz` |
| HDMI | nothing; `vsync_adjust=0` or `1` if the display refuses 70 Hz | nothing to set |
| Direct video (a DAC or a scaler on the HDMI connector) | `direct_video=1`, and `composite_sync=0` for a VGA monitor behind it | nothing to set |

The analog port and HDMI work at the same time. The FAQ has the reasons and the details
for each display, and how update_all can install the core and keep it current.

## What is new in release 18

Built on z486 20261207, and mostly about what a monitor or a scaler receives.

**A faster CPU, from upstream.** z486 20261207 replaces the old 80386 microcode and its
fast paths with one wide micro-op pipeline and adds branch prediction. Upstream's figures
at 85 MHz against 20261025: 3DBench +21 %, Doom +10 %, Quake +13 %, Norton SysInfo +56 %,
with 16-bit programs gaining most. Its own caution applies here too: "There may be some
instabilities. We'll fix them over time." In the launch test here, 42 games against release
17's run of the same list, 40 ended in the same kind of screen and two did better: Apache,
which page-faulted at startup before, starts, and Beneath a Steel Sky plays its intro where
it had stopped with an error.

**Every mode on the VESA and IBM position (issue #3).** Release 17 put the picture where
IBM's register values put it. The core's VGA BIOS is Tseng's, though, and after loading a
mode it delays the horizontal sync by one character, two in mode 13h, for the video DAC it
finds. On a card with that DAC the pixels leave a character later as well, so there the
picture ends up on the standard place; the core's DAC had no such delay, and every picture
sat a character early against the sync: 8 dots in text and the 640-dot modes, 16 in mode
13h and in the 320-pixel EGA and CGA modes. A scaler that takes a fixed window after the
sync cut the left edge, three pixels in 320x200 games on a RetroTINK. The core now delays
the pixels as that DAC does. From the end of the sync to the picture it is 54 dots in
text, 48 in the 640-dot modes and mode 13h and 88 in 800x600, the timing tables' own
figures, and 32 or 36 in the 40-column modes with their longer sync.

**800x600 is complete.** Two faults, both in this mode only, because the BIOS's 800x600
timing leaves less room around the picture than any other. The first column of the picture
was black on the analog port and over direct video (two columns in the 16-colour mode): the
VGA block switched its colour look-up off during blanking one dot late, and this timing
ends the blanking in the very character before the picture. Upstream z486 and ao486 have
the same gate; HDMI never showed it in the 256-colour modes, where the scaler reads the
picture memory itself. And over direct video the last line was missing: the MiSTer
framework ends the picture it sends three lines before the vertical sync, and VESA's
800x600 has one blank line there. The fork now ends it one line before the sync, the one
place where it changes a file of the framework.

**1024x768 over direct video.** Since release 14 an HDMI-to-VGA adapter gave a VGA monitor
no picture in this mode and a scaler a noisy one, while the analog port was clean. The
logic on the pixel clock had only been checked for 14 MHz by the timing analysis and was
good for 61; 1024x768 runs it at 65 and the 24-bit mode at 75. The clock is now constrained
for its fastest rate, and the logic is good for over 100 MHz.

**Audio Boost does what its name says.** With it at 2x or 4x some games got quieter instead
of louder and their loud passages cracked (The Secret of Monkey Island with MT-32 music lost
13 dB at 2x): the Sound Blaster's last sample stays in the mix as a constant offset, which
pushed everything past the booster's knee, and the booster wrapped around where it should
limit. The mix now carries no offset and the booster saturates: the same scene gains 6 dB
at 2x and 12 dB at 4x. Stock z486 and ao486 have the same fault.
[docs/AUDIO_BOOST.md](docs/AUDIO_BOOST.md) has the cause, the fix and the measurements.

**Five small corrections in the VGA block,** each found by reading the code against the
standard or taken from ao486: the Character Map Select register shows the font block it
names when both of its fields name the same block; write mode 3 applies the logical
function (AND, OR, XOR) as the other write modes do; the CRTC index register reads back at
3B4h as well as at 3D4h; the screen is dark while the sequencer is held in reset (ao486
#248); and a program that moves the vertical retrace during a frame gets one sync pulse
per frame, not two (ao486 #247). `tests/programs/vga3.asm` is a DOS program that shows the
first three on any PC, a real one included.

**Room on the chip.** The block that retunes the pixel clock's PLL was Intel's full
reconfiguration core, 1,240 logic cells; it is now the cut-down copy of that core which the
MiSTer framework itself uses for the HDMI clock, about 220, with the same clock rates
measured on the hardware in every mode. The core fills 93 % of the FPGA instead of 98. Two
parts of the stock build are left out all the same: upstream's new hardware debugger
(`z486-dbg`; the stock core has it, and if you need it in the fork, open an issue) and the
framework's composite and S-Video encoder (`vga_mode=svideo` or `cvbs`), which was never
usable with this core as shipped.

What you will notice: on a CRT, text and the 640-dot modes sit about 3 mm further right
than with release 17, mode 13h and the EGA and CGA 320x200 games twice that, and those
games now line up with the DOS prompt; the monitor's horizontal position may want one
touch. A scaler on the analog port or behind an HDMI-to-VGA adapter needs its crop set once
more, since every picture moved; the FAQ has what a RetroTINK needed here. The picture
through the HDMI scaler does not move, and neither does the TV output. Nothing in the
settings resets. The boot ROMs are upstream's as before, those of its 20261207 release.

Issue #2 (colours dropping out in 320-pixel EGA and CGA games on some VGA monitors) is
confirmed cured by its reporter with release 17.

What the earlier releases changed is in [CHANGELOG.md](CHANGELOG.md).

## Where things are

The changes are on branch `native-vga`; `main` tracks upstream. Experiments live on
`exp/*` branches; the pixel clock's development history is `exp/dot-clock-master`.
The rbf of the current release is attached to the [Releases page](../../releases); what
each release changed is in [CHANGELOG.md](CHANGELOG.md); the rbf files of every build
made along the way, with a description of each, are in [`builds/`](builds/BUILDS.md).
Branch `db` carries nothing but the MiSTer Downloader's database of the fork and its ini
file. Nothing here has been submitted upstream. The upstream README, as it is in the
version this fork is built on, follows at the end of this file after the thanks.

## FAQ

**Where do I get the core and how do I install it?**
Download `z486nv_<date>.rbf` from the [Releases page](../../releases) and copy it to
`/media/fat/_Computer`, next to the stock core if you keep one. Everything else is
the stock core's: the boot ROMs and disk images in `/media/fat/games/Z486`, the SDRAM
module, the MiSTer main version (see the upstream README at the end). Every build
made along the way, with notes, is in [`builds/`](builds/BUILDS.md).

**Can update_all or the MiSTer Downloader install and update it?**
Yes, from release 17 on, through a database of the fork's own; the core is not part of
the MiSTer distribution or of update_all's lists. Put a file named
`downloader_z486nv.ini` into the root of the SD card (`/media/fat`), next to
`downloader.ini`, with these three lines:

```ini
[z486nv]
db_url = https://raw.githubusercontent.com/janisc/z486_MiSTer/db/db.json
filter = z486nv
```

The file is also [on the `db` branch](../../blob/db/downloader_z486nv.ini), ready to copy.
From then on every run of update_all or of the Downloader installs the current
`z486nv_<date>.rbf` in `_Computer` and removes the one it installed before. That one file
is all the database touches: no ROMs, no disk images, no settings, and nothing of the
stock core, which keeps coming from upstream. A core you copied in by hand under an older
date is not removed, so delete it once. The `filter` line keeps a download filter of your
own, if you have set one, from skipping this core. Drop-in files like this are read by
Downloader 2.4 (March 2026) and newer; the same three lines at the end of `downloader.ini`
do the same. To leave, delete the ini file and the core.

**I use a VGA monitor. What do I need?**
Connect it to the analog output and make sure MiSTer.ini has `composite_sync=0`.
Nothing else. The core puts real VGA timing on that port, 31.5 kHz with separate
horizontal and vertical sync, which is what any VGA monitor from 1987 on accepts;
the framework's composite sync option would merge the two syncs, and many PC
monitors do not take that. There is no multisync requirement and no OSD setting.

**Can I use HDMI instead of, or together with, the VGA output?**
Yes, both are always on. HDMI carries the scaler picture as on every core, the
analog port the raster. The one catch is that the raster now has its real refresh
rate: 70 Hz in the 400-line DOS modes, 54 Hz in the BIOS's 800x600 modes (a 36 MHz
clock, as on a real card of that class). The stock core's VSync option retimed
everything to 60 Hz for HDMI; that option is gone. With `vsync_adjust=2` the HDMI
output follows the real rate, and some TVs and monitors refuse 70 Hz. If HDMI stays
blank, set `vsync_adjust=0` (the MiSTer default) or `1`; the scaler then
frame-converts to 60 Hz. The analog output is not affected. A different
thing is an HDMI picture that goes black while the OSD still draws: that was a bug in
the framework's scaler after many video-mode changes, fixed upstream in August 2026 and
carried in this core since release 9b (`z486nv_20260913b`).

**The stock core has a VSync option with 60 Hz and Variable. It is gone here and my
HDMI display shows no picture. Why, and what can I do?**
That option retimed the core's own dot clock to make the raster 60 Hz. That gives
a 27 kHz line rate, which no VGA monitor accepts, so it has no place when the
analog port carries the real timing. `vsync_adjust=0` in MiSTer.ini gives the HDMI
output the same fixed 60 Hz, by frame conversion in the scaler, and the CRT keeps
its real 70 Hz.

**I want to play DOS games on a 15 kHz TV or arcade monitor. How?**
Set `Analog output` to `TV 15kHz` in the OSD's Audio & Video page, and keep
`composite_sync=1` in MiSTer.ini if the set wants sync on the H line, as SCART sets
do. The core then makes a real 15 kHz raster out of the VGA picture: every VGA line
lasts 31.8 us whatever the mode, so one line played out over the time of two is a
15.73 kHz line, and one line in two is shown. The 320x200, 320x240 and EGA 200-line
modes, which VGA scans twice, come out complete as true 240p: Doom, the LucasArts and
Sierra adventures, Keen. Text and the 640x400 and 640x480 modes lose every other row
and are readable rather than pretty. With `TV picture` at `Native size` nothing is
scaled: 200 rows are 200 TV lines, a little less than the 240 a TV shows, so there is a
black band above and below the picture. `Fill` shows every fifth scanline twice, so
200 rows become 240 lines and fill the screen, the same 1.2 stretch the scaler gives
but with sharp lines; the SVGA framebuffer modes are left at native size. The picture
is centred in the standard 240-line window; sets differ in their own centring, so
`TV H-position` and `TV V-position` nudge it in steps of half a microsecond and four
lines. The TV options only appear in the menu while the analog output is set to TV. With `Fill` the outermost lines fall into the set's overscan.
`TV hi-res modes` decides what happens to text and the
640x400 and 640x480 modes: `Line drop` shows every other row progressively,
`Interlace` shows all of them as two fields, the way a TV shows 480i, sharp but with
the flicker that goes with it; the 200-row modes stay 240p either way. HDMI keeps the
normal 31 kHz picture at the same time (with `Fill` it shows the stretched frame too).

VGA's 200- and 400-line modes run at 70 Hz and consumer TVs lock to 50 or 60 Hz only.
With the default `TV frame rate` of `60 Hz` the core pads those frames to 60 Hz;
software that paces itself on the vertical retrace then runs at 60 instead of 70, as
it did with the stock core's old VSync 60Hz option. Arcade monitors and PVMs that take
70 Hz can use `Native`. Modes the set cannot show, 800x600 and up and UniVBE's 35 Hz
modes, turn the screen dark green until the software returns to a supported mode; the
OSD still works on it. A few characters cut off at the left and right are the set's
overscan.

The scaler is the alternative if you want the screen filled: it scales the picture to
240 lines and frame-converts 70 Hz to 60 with a dropped frame now and then:

```ini
[z486]
vga_scaler=1
vsync_adjust=0
video_mode=1440,32,124,120,240,4,3,15,27000
```

Then set Aspect ratio to Full Screen in the OSD's video settings, otherwise the
framework fits the 4:3 picture into the wide frame as a narrow strip. The pixel
clock is 27 MHz with 1440 dots rather than 13.5 MHz with 720 because the HDMI PLL
cannot synthesise 13.5 MHz exactly; at 27 MHz it is exact and the TV sees identical
sync.

**I use a DAC on the HDMI connector (direct video). What do I need?**
`direct_video=1` in that ini, as for any core; the framework routes the raster to
the HDMI pins. For a VGA monitor on the DAC add `composite_sync=0`. If the same
ini serves other cores, `forced_scandoubler=1` keeps them at 31 kHz too; this core
ignores it, its raster is never below 31 kHz.

**I use a scaler (RetroTINK, OSSC) on the analog port or behind an HDMI-to-VGA adapter. What should I know?**
The signal is a VGA card's, with every mode on the VESA and IBM position since release 18,
so the scaler's PC presets apply. Three things from a RetroTINK 6X tried here. Its presets
are not one reference: the DOS 400-line preset sat about 9 dots before the standard
position and the 640x480 preset a dot and a half before it, so each mode wanted one auto
crop: one for 320x200 and 640x400 together, one for 640x480, one for 800x600, and a full
one for 320x240 (Mode X has 527 lines a frame, for which there is no preset). The crops
are kept per input signal, but only once the profile is saved. And the BIOS's 1024x768 has
a line of 1328 dots where VESA's has 1344: it wanted Samples per Line 2656 and the right
edge trimmed by hand, the auto crop came out about 16 dots too far left there. A scaler on
the HDMI connector that reads MiSTer's direct-video metadata is told the picture's place
and size by the framework, as on every core.

**How do I tell the fork from the stock core, and can I keep both?**
The builds are named `z486nv_<date>` (nv for native video) so they sit next to the
stock `z486_<date>.rbf` in `_Computer`; load whichever you want. Both report the same
core name to MiSTer, so they share `config/Z486.CFG` (OSD settings, boot order, the
mounted images), the `games/Z486` folder and the `[z486]` section of MiSTer.ini. The
OSD's bottom line shows `nv-yymmdd` on this fork and, from z486 20261012 on, `vyymmdd`
on the stock core, which is how you tell which one is loaded.

**Do I need UniVBE?**
Not for games that use the BIOS's VBE 1.2 modes, which includes the 15/16/24-bit
hi-colour ones. Games that require VBE 2.0 need SciTech UniVBE or Display Doctor
5.3a or later; those identify the card as an ET4000 and install. If you install a
new core build over an old UniVBE setup, run UVCONFIG once: it caches what it
detected, including the RAMDAC.

**Is there a Gravis UltraSound?**
Yes, as an experiment, since release 11, and off by default. Switch `Gravis
UltraSound` to `On` on the OSD's Audio & Video page and the card is there at the
usual place: port 240h, IRQ 7, DMA 7, 1 MB of sample memory, so
`SET ULTRASND=240,7,7,7,7` in AUTOEXEC.BAT. The Sound Blaster stays at 220h, IRQ 5,
DMA 1 and 5, so one disk can serve both. The card is xolod79's GF1 model from the GUS
branch of ao486_MiSTer, unchanged; what is new is where its memory lives, in the HPS
DDR3, because the SDRAM is z486's main memory ([docs/GUS.md](docs/GUS.md) explains
how, and how to do the same in the stock core). Gravis's own software (ULTRINIT, the
patch set for MIDI, the players) is not included; the old-software archives carry it,
and the Future Crew demo disk of the 0MHz collection comes with a set. The resources
are fixed: a program that insists on another IRQ, another DMA channel or an 8-bit DMA
channel should be pointed at the Sound Blaster instead. Not tried yet: a game that
uses an SVGA mode and the GUS at the same time; the fork's own test program for that
combination is clean.

**Some settings disappeared from the Audio & Video menu. Why?**
Compared with the stock core, three options are gone and two are added. Gone are
`VSync`, which retimed the raster to 60 Hz and has no place when the analog port
carries the real timing, and `16/24bit mode` and `16bit format`, which asked the
user to guess the pixel format of the hi-colour modes. Added are `Analog output`
and `Gravis UltraSound`. The emulated RAMDAC now has the command register
the BIOS and the Windows driver program, so the format is whatever they set, as on
a real card. `Border` stays and applies to both outputs; since release 13 it is off by
default, as upstream and ao486 have it. The aim was to remove
combinations that did not make sense, not functionality; if something you need is
missing, open an issue.

**Which modes do not work on the CRT?**
A full VBETEST sweep of every VBE mode found these limits. 1280x1024 loses the CRT: this
BIOS runs it interlaced from a 36 MHz clock, below 30 kHz (HDMI shows it). 1024x768 in 8 and
15/16 bit works at 60 Hz (48 kHz): the core gives the ET4000's clock index 2 the 65 MHz a
real 1024x768 board has, for these framebuffer modes only. Since release 14 those 65 MHz
pixels are exact; before, their widths alternated between one and two clocks of the core's
85 MHz, which showed as stair steps on one-pixel lines. The 16-colour
modes above 64 KB per plane, 1024x768 and 1280x1024, stay at 32.5 MHz (below 30 kHz) and
also repeat the picture vertically: the legacy VGA memory is four 64 KB planes, as in stock
and ao486. 800x600 in 24 bit is beyond the analog port at the core's 85 MHz. UniVBE's own
640x350 and 640x400 15-bit modes program a halved dot clock and run at 15.7 kHz; the BIOS's
15-bit modes are fine. Everything at 320x200, 640x400, 640x480 and 800x600 in 8, 15 and 16
bit, and 640x480 in 24 bit, works on both outputs. One VBETEST screen is off by design: its
24-bit horizontal scroll walks a 1360-pixel-wide buffer sideways by single pixels, which
three bytes per pixel and a start address counted in four-byte units cannot express; the
CRT snaps to 2.67-pixel steps and HDMI shows the window displaced. No program scrolls a
banked 24-bit buffer that way.

**What else is known not to work?**
The video limits of the fork are in the entry above. What the tests have turned up
beyond them shows on the stock core as well:

- Aladdin stops with an XMS allocation error, the same on the stock core.
- Beneath a Steel Sky wanted `RAM Size` at 16 MB up to release 17 and ended in a fault
  otherwise. In release 18's launch test it played its intro, where release 17 had stopped
  with "Heap is corrupted" on the same set-up. It has not been played further.
- Apache page-faulted at startup on every z486 up to 20261025, stock included. With release
  18 it starts. It has not been played further either.

When a program misbehaves, `CPU Pipeline: Compatible` on the OSD's Hardware page is the
first thing to try; the page also has switches for the L1 cache and the x87. The CPU of
z486 20261207 is new, and upstream expects some instabilities from it: if a program that
ran on release 17 fails on 18, say so in an issue. On the fork's side: two parts of the
stock build are left out since release 18, upstream's hardware debugger (`tools/z486-dbg`)
and the framework's composite and S-Video encoder (`vga_mode=svideo` or `cvbs` in
MiSTer.ini, which needs a 15 kHz raster and an entry for the core in `yc.txt`, and never
had one for this core); RGB, component video and the TV output are as before. The Gravis
UltraSound has fixed resources and has not been tried together with an SVGA game (see its
entry).

**Which z486 is this built on?**
Release 18 is built on z486 20261207 (nand2mario main `4d1d27b`: the release and the one
commit after it, a fix in the real-time clock), upstream's current release on the day of
ours. A change to the OPL port timing that upstream merged on that same day is not in it.
From upstream come, among much else, the CPU of 20261207 with its
micro-op pipeline and branch prediction, the x87 with real transcendentals, the shared
folder with DOS through MISTERFS, CPU speeds down to 3 MHz-equivalent for speed-sensitive
software and the game fixes of every version up to that one; the upstream README at the
end describes the core itself. Its hardware debugger is the one part of 20261207 the fork
leaves out. The fork changes the video path and adds the sound card; the CPU is
upstream's, unchanged. Which upstream version each release was built on, and what came
with it, is in [CHANGELOG.md](CHANGELOG.md).

**How is it tested?**
Every release binary is tried on real hardware before it goes out: a VGA CRT on the
analog port and an HDMI display, and for the changes that touch them a 15 kHz TV, an
HDMI-to-VGA adapter on direct video and a scaler behind it. Around that there are five
kinds of checks:

- The fork's own DOS test programs: register and mode dumps, retrace counters, edge
  blocks and a pixel ruler that are measured column by column on a capture in every
  mode class, VRAM banking, a resident INT 10h logger, memory and DMA read-back tests
  for the Gravis UltraSound. They and the debug floppy are described in
  [`builds/BUILDS.md`](builds/BUILDS.md).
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

Run by hand on the CRT at one release or another: DOS text modes, Doom, Commander Keen
1 and 2 (EGA), SimCity 2000 and Panzer General (640x480x256), Steel Panthers, Indiana
Jones Desktop Adventures under Windows 3.1 (640x480 hi-colour), Scorched Earth 1.5 at
1024x768, Descent, Lemmings, Full Throttle, Day of the Tentacle, Alone in the Dark 1 and
2, BattleTech, Crusader: No Regret, Beneath a Steel Sky, and the demos Copper (per-line
raster tricks), Legend, Demoded and Second Reality, the last three with the Gravis
UltraSound as well. What each release was checked with is in
[CHANGELOG.md](CHANGELOG.md). No release is run through every game, so reports are
welcome.

**How do I report a problem?**
Open an issue on this repository. What helps most:

- the release, as the OSD's bottom line shows it (`nv-yymmdd`);
- the display and how it is connected: analog port, HDMI or direct video, and the model
  of the monitor or TV;
- the program, and its video mode if you know it;
- the video settings of your MiSTer.ini (`composite_sync`, `vsync_adjust`,
  `vga_scaler`, `direct_video`) and the OSD's `Analog output`;
- a photo of the screen, which says more than a description.

If you can, try the same on the stock core (`z486_<date>.rbf`). A fault that is there
too comes with what the fork inherits, and upstream is the place for it
([nand2mario/z486_MiSTer](https://github.com/nand2mario/z486_MiSTer), or the forum
thread linked in the upstream README below); one that only the fork shows is ours.

**Will this go into z486 or ao486?**
Maybe. This started as an experiment and we are happy with the result, but more
testing by more people is needed first. Do not wait for pull requests: the code is
here under the same terms as the files it lives in (the ao486 BSD licence for the
video code, Apache 2.0 for the z486 CPU), so if you want it somewhere, take it
there.

## How it works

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
scaler, and the exceptions in the FAQ are MiSTer.ini settings handled by the
framework. The `Border` option shows or hides the overscan border on both outputs (the framework
blanks the analog picture with the same signal the scaler crops to).

The raster is timed by a real pixel clock. A reconfigurable PLL
generates each mode's rate (25.175, 28.322, 32.5, 35.9 and 65 MHz, 75 MHz for 24-bit
colour, each nudged by a few hundred ppm so that a line is a whole number of cycles
of both clocks); the renderer keeps the 85 MHz system clock with its pixel enable
slaved to the PLL's edges, and a small FIFO per raster re-times pixels and syncs
into the pixel-clock domain, so the DAC switches on dot boundaries and the HDMI
direct-video stream is a standard timing with repetition 1. The PLL is reprogrammed
at each mode switch by the framework's own cut-down reconfiguration core, the one it
uses for the HDMI clock.
[docs/DOT_CLOCK.md](docs/DOT_CLOCK.md) has the pieces, the measurements and the
lessons; why it replaced the counter of the first thirteen releases, and what it
costs, is in [CHANGELOG.md](CHANGELOG.md) under release 14.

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

The Gravis UltraSound is xolod79's GF1 model (`src/soc/sound/gus/gf1.v`, unchanged)
with a new wrapper around it. The model treats the chip's 9.88 MHz clock as a signal
it samples, so the wrapper generates that clock and holds it while the sample memory
answers; the memory can then be anything with a request and an acknowledge, here a
third master on the DDR3 port next to the framebuffer paths. The chip never notices
the slower memory, and the held clock is repaid afterwards, so the pitch stays right.
One consequence of the held clock (an access from the CPU has to wait for the chip's
memory cycle), the memory port, the cost and the tests are in
[docs/GUS.md](docs/GUS.md), which also says how to put the same into the stock core.

### What the fork changes in the MiSTer framework (`sys/`)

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
  ([docs/DOT_CLOCK.md](docs/DOT_CLOCK.md), "Lessons").
- `z486_mister.sdc` constrains the dot clock for its fastest rate. It is read after
  `sys/sys_top.sdc`, whose derived clock for that PLL is its power-up 14 MHz.
- `z486_mister.qsf` sets the framework's own switch `MISTER_DISABLE_YC`, which leaves the
  composite and S-Video encoder out.
- `tests/dv_sink_prep.py` cuts the direct-video stage, `sync_fix` and `csync` out of
  `sys_top.v` to build its bench, and stops with a message when a piece is not where it was:
  a framework update that moves them shows up there first.

One thing to expect: since May 2026 the MiSTer template keeps the `emu` ports in an include
file (`sys/emu_ports.vh`). Upstream z486's copy of the framework is older; when it moves to
that layout, the port additions of the first two rows go into that file.

## Thanks

This fork exists because of other people's work:

- **nand2mario** for the z486 CPU and the z486_MiSTer core, the platform all of this
  runs on, and for keeping it moving.
- **Aleksander Osman** for ao486, whose VGA and ET4000 model (`src/soc/vga.v`) is
  what the native output extends.
- **Alexey Melnikov (sorgelig)** and the MiSTer-devel contributors for the MiSTer
  framework, the analog output path and the scaler integration, and **Till Harbaum**
  for the origins of the HPS interface.
- **TEMLIB** for the ascal scaler, including the August 2026 fix this fork carries.
- **xolod79** for the Gravis UltraSound: the GF1 chip model and its register glue
  come from the GUS branch of his ao486_MiSTer fork (since merged into MiSTer-devel's
  ao486), and the GF1 file is his, unchanged.
- SciTech's VBETEST, the DOSBox-X project and the CRT Terminator SCROLL tool did the
  measuring and the reference work during testing.

---

> **The original README.** Everything below is nand2mario's README of the upstream
> core, as it is in the version this fork is built on, unchanged.

# z486 MiSTer core

z486_MiSTer is a PC core for MiSTer built around the
[z486 CPU](https://github.com/nand2mario/z486), an 80486-class pipelined FPGA
CPU written in SystemVerilog with integrated x87 floating-point support.

At 85 MHz on the DE10-Nano, the `20261211` release runs the maximum-detail
DOOM timedemo at **42.4 FPS**, 3DBench at **86.2 FPS**, PC Player Benchmark at
**20.7 FPS**, Quake at **11.7 FPS**, and Norton SysInfo at **236.7** — roughly
486DX4-100 to Am5x86-133 class across DOS, Windows 3.11, Windows 95, and
Windows NT 4.0.

The core uses MiSTer SDRAM for system memory and supports 16, 32, 64, or 128 MB
configurations. Video hardware provides VGA and ET4000-compatible SVGA modes.

## Trying It

z486_MiSTer requires an SDRAM module. The SDRAM XS-D v2.5 module has been
verified to work. It also requires MiSTer main `MiSTer_20260823` or newer;
run `Scripts` → `update` before installing the core.

Download the latest build from the
[releases page](https://github.com/nand2mario/z486_MiSTer/releases), then place
the files as follows:

- `z486_*.rbf` in `/media/fat/_Computer`
- [boot0.rom](verilator/boot0.rom), [boot1.rom](verilator/boot1.rom), and disk
  images (`.vhd`) in `/media/fat/games/Z486`

Development and compatibility discussion is available in the
[MiSTer FPGA forum thread](https://misterfpga.org/viewtopic.php?t=10667).

## Shared folders, CPU speed, and debugging

* [MISTERFS](doc/misterfs.md) shares `/media/fat/games/Z486/shared` with DOS using the current ao486 driver. If using EMM386, reserve `CE00-CFFF` before loading the driver.
* The OSD offers Full, 56, 30, 15, 6, 5, 4 and 3 MHz-equivalent execution rates. Existing four-speed SYSCTL commands remain compatible; use the OSD for the four new rates. The [SYSCTL interface](doc/sysctl.md) documents core/version detection for future utility updates.
* The [hardware debugger](doc/hw_debug.md) (`tools/z486-dbg`) provides non-intrusive live status/CPI inspection, hardware breakpoints, exception/watchdog traps, cycle/instruction stepping, trace ring capture, and live `CR3` page-table walks over SSH on the DE10-Nano.
