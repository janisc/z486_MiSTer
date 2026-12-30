# z486_MiSTer, native VGA output fork

This is a fork of [nand2mario/z486_MiSTer](https://github.com/nand2mario/z486_MiSTer).
The changes were written by an AI (Claude); the goals came from the repository owner,
who tested every build on real hardware. It changes what the MiSTer analog output
carries: the core's own raster, as a VGA card would send it, instead of the scaler's
fixed-mode picture. The SVGA modes come out of that port as well, in 256 colours, 15/16-bit
and 24-bit, up to 1024x768. The core also has a Gravis UltraSound, as an experiment, and
everything of upstream z486, whose README is at the end of this file.

## Quick start

Copy `z486nv_<date>.rbf` from the [Releases page](../../releases) to `/media/fat/_Computer`,
or let update_all do it ([Installing and updating](#installing-and-updating)). The boot
ROMs, the disk images and the MiSTer main version are the stock core's. Since release 22 the
core needs no SDRAM module, as the stock core; the Gravis UltraSound does. Then find your
display:

| Your display | MiSTer.ini | OSD | What to expect |
|---|---|---|---|
| **VGA monitor** on the analog port | `composite_sync=0` | nothing to set | What a VGA card shows: 31.5 kHz lines, 70 Hz in the 400-line DOS modes, 60 Hz in 640x480, one monitor adjustment for every DOS mode. Any VGA monitor will do. Not shown: 1280x1024, the 16-colour modes at 1024x768 and above, 800x600 in 24 bit. |
| **15 kHz TV or arcade monitor** on the analog port | `composite_sync=1` if the set wants its sync on one line, as SCART sets do | Audio & Video: `Analog output` to `TV 15kHz`, then the TV options below | 320x200 and 320x240 games as true 240p. Text and the 640-wide modes lose every other row, or flicker when interlaced. 800x600 and above turn the screen dark green until the program leaves the mode. |
| **HDMI display** | nothing; `vsync_adjust=0` or `1` if the display refuses 70 Hz | nothing to set | The scaler's picture, as on every core, at the same time as the analog port. The filters of the Video processing menu work as on other cores since release 20. |
| **HDMI-to-VGA DAC** on the HDMI connector (direct video) | `direct_video=1`, and `composite_sync=0` for a VGA monitor behind it | nothing to set | The same raster as on the analog port, with exact pixel timing. `forced_scandoubler=1`, if the ini has it for other cores, is ignored: this raster is never below 31 kHz. |
| **Scaler with a direct-video input** (RetroTINK 4K) on the HDMI connector | `direct_video=1` | nothing to set | The raster arrives digitally, pixel for pixel, and MiSTer tells the scaler the picture's size and place: the cleanest path to a modern display. A user runs it on a RetroTINK 4K, where the automatic crop starts three dots late; a crop set by hand gives the complete picture ([issue 3](https://github.com/janisc/z486_MiSTer/issues/3)). I do not have such a scaler: reports, measurements and any help are welcome. |

The TV options appear in the menu while `Analog output` is `TV 15kHz`:

| TV option | Choices | When to use which |
|---|---|---|
| `TV picture` | `Native size`, `Fill` | `Native size` shows 200 rows as 200 lines, with a black band above and below. `Fill` stretches them to 240 lines. |
| `TV H-position`, `TV V-position` | steps | Centre the picture on your set. |
| `TV hi-res modes` | `Line drop`, `Interlace` | For text and the 640-wide modes: every other row, or all rows as two fields, sharp but flickering. |
| `TV frame rate` | `60 Hz`, `Native` | `60 Hz` for consumer sets, which do not lock to VGA's 70 Hz. `Native` for arcade monitors and PVMs that do. |

[docs/DISPLAYS.md](docs/DISPLAYS.md) has the reasons and the details for each display.

## What is new in release 22

- **A faster CPU again, from upstream z486 20261228,** and the core needs no SDRAM module: the
  main memory has moved into the DE10-Nano's own DDR3. Upstream's figures against 20261222:
  Quake 18.2 frames a second (16.8), Doom 54.5 (48.6), 3DBench 132.8 (106.2).
- **Beneath a Steel Sky and BattleTech: The Crescent Hawk's Revenge start again.** Release 21
  had inherited a Sound Blaster fault from upstream that stopped both; upstream fixed it.
- **The Gravis UltraSound keeps its samples in the SDRAM module, as on ao486.** The module was
  free once the main memory moved, so the card has a memory of its own and never queues behind
  the CPU's memory traffic. It now needs the module: without one, its menu line is not shown.
  Second Reality's music plays frame for frame as on ao486.
- **Two fixes for the native picture, by flynnsbit:** the 320x200 hi-colour modes (10Dh, 10Eh)
  showed the picture one pixel to the left, and a program that sets the CRTC's vertical
  blanking end to 0 lost the picture's first line.
- **Nothing in the settings resets,** and the boot ROMs are those of upstream's 20261211
  release, as before.

Every release is in [CHANGELOG.md](CHANGELOG.md).

## Installing and updating

**By hand.** Copy `z486nv_<date>.rbf` from the [Releases page](../../releases) to
`/media/fat/_Computer`, next to the stock core if you keep one. Everything else is
the stock core's: the boot ROMs and disk images in `/media/fat/games/Z486`, the MiSTer
main version (see the upstream README at the end). Every build
made along the way, with notes, is in [`builds/`](builds/BUILDS.md).

**With update_all or the MiSTer Downloader.**
From release 17 on both can install the core and keep it current, through a database of the
fork's own; the core is not part of the MiSTer distribution or of update_all's lists. Put a
file named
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

**Beside the stock core.**
The builds are named `z486nv_<date>` (nv for native video) so they sit next to the
stock `z486_<date>.rbf` in `_Computer`; load whichever you want. Both report the same
core name to MiSTer, so they share `config/Z486.CFG` (OSD settings, boot order, the
mounted images), the `games/Z486` folder and the `[z486]` section of MiSTer.ini. The
OSD's bottom line shows `nv-yymmdd` on this fork and, from z486 20261012 on, `vyymmdd`
on the stock core, which is how you tell which one is loaded.

## Gravis UltraSound

The core has one since release 11, as an experiment and off by default. Since release 22 it
needs the SDRAM module, which holds its sample memory as on ao486; without a module the menu
line is not there. Switch `Gravis UltraSound` to `On` on the OSD's Audio & Video page: port
240h, IRQ 7, DMA 7, 1 MB of sample memory, so `SET ULTRASND=240,7,7,7,7` in AUTOEXEC.BAT.
The Sound Blaster stays at 220h, IRQ 5, DMA 1 and 5, so one disk can serve both. Gravis's own
software (ULTRINIT, the patch set, the players) is not included. The resources are fixed, and
the card has not been tried together with an SVGA game. [docs/GUS.md](docs/GUS.md) has the
rest.

## UniVBE

You do not need it for games that use the BIOS's VBE 1.2 modes, which includes the
15/16/24-bit hi-colour ones. Games that require VBE 2.0 need SciTech UniVBE or Display Doctor
5.3a or later; those identify the card as an ET4000 and install. If you install a
new core build over an old UniVBE setup, run UVCONFIG once: it caches what it
detected, including the RAMDAC.

## Known limits

Limits that belong to one display are in the table at the top. The others:

- **Three menu options of the stock core are gone:** `VSync`, `16/24bit mode` and
  `16bit format`. None is needed here: the analog port carries the real timing, and the
  pixel format is what the BIOS or the driver sets, as on a real card.
- **The Gravis UltraSound needs the SDRAM module** since release 22, as on ao486. The rest of
  the core runs without one.
- **Two parts of the stock build are left out for room:** upstream's hardware debugger
  (`z486-dbg`) and the composite and S-Video encoder (`vga_mode=svideo` or `cvbs`).
- **UniVBE's own 640x350 and 640x400 15-bit modes** do not reach a CRT, and its 35 Hz modes
  do not reach a TV. The BIOS's 15-bit modes are fine.
- **When a program misbehaves,** try `CPU Pipeline: Compatible` on the OSD's Hardware page
  first.

## Reporting a problem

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

## The project

**Built on.** Release 22 is built on z486 20261228 (nand2mario main `272461a`). The CPU is upstream's,
unchanged; the fork changes the video path and adds the sound card. Which upstream version
each release was built on is in [CHANGELOG.md](CHANGELOG.md).

**Tested.** Every release binary is tried on real hardware before it goes out, with the fork's own DOS
test programs, an automatic launch check over a few dozen games, simulation and
measurements read back from the hardware. No release is run through every game, so reports
are welcome. [docs/TESTING.md](docs/TESTING.md) has the methods, the games and the record
of each release.

**Upstream.** Three fixes have gone out. In December 2026 the first picture dot of 800x600, three
register corrections in the VGA block and the Audio Boost fix were offered as pull
requests: ao486 merged them (MiSTer-devel/ao486_MiSTer #257, #258 and #259), at z486 they
are open (nand2mario/z486_MiSTer #134, #135 and #136). Whether the native video output
itself goes upstream is open. This started as an experiment and we are happy with the
result, but more testing by more people is needed first. Do not wait for pull requests: the code is
here under the same terms as the files it lives in (the ao486 BSD licence for the
video code, Apache 2.0 for the z486 CPU), so if you want it somewhere, take it
there.

## More documentation

- [docs/](docs/README.md): the displays in detail, how the video output works, the pixel
  clock, the picture's position, the Gravis UltraSound, how it is tested.
- [CHANGELOG.md](CHANGELOG.md): what each release changed.
- [builds/](builds/BUILDS.md): the rbf of every build made along the way, with notes.

The changes are on branch `native-vga`; `main` tracks upstream, and `db` carries the MiSTer
Downloader's database of the fork. The upstream README, as it is in the version this fork
is built on, follows at the end of this file after the thanks.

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
- **flynnsbit** for the two native-picture fixes of release 22, found in his fork of this
  one ([flynnsbit/z486_MiSTer](https://github.com/flynnsbit/z486_MiSTer)).
- **xolod79** for the Gravis UltraSound: the GF1 chip model and its register glue
  come from the GUS branch of his ao486_MiSTer fork (since merged into MiSTer-devel's
  ao486), and the GF1 file is his, unchanged. Since release 22 the card's sample memory
  runs on ao486's SDRAM controller, written by Sorgelig.
- SciTech's VBETEST, the DOSBox-X project and the CRT Terminator SCROLL tool did the
  measuring and the reference work during testing.

---

> **The original README.** Everything below is nand2mario's README of the upstream
> core, as it is in the version this fork is built on, unchanged.

# z486 MiSTer core

z486_MiSTer is a PC core for MiSTer built around the
[z486 CPU](https://github.com/nand2mario/z486), an 80486-class 8-stage
pipelined FPGA CPU written in SystemVerilog with integrated x87 floating-point
support.

At 90 MHz (45 MHz SoC bus) on the DE10-Nano, the `20261228` release runs the
maximum-detail DOOM timedemo at **54.5 FPS**, 3DBench at **132.8 FPS**, PC
Player Benchmark at **26.3 FPS**, Quake at **18.2 FPS**, and Norton SysInfo at
**388.6** — Pentium 90–100 class across DOS, Windows 3.11, Windows 95,
Windows NT 4.0, DOOM, Quake, and Diablo.

The core uses the DE10-Nano's on-board 64-bit HPS DDR3 memory for guest RAM
(supporting 16, 32, 64, or 128 MB configurations) — **no external SDRAM module
is required**. Video hardware provides VGA and ET4000-compatible SVGA modes.

## Trying It

z486_MiSTer runs on a stock DE10-Nano with no SDRAM add-on required. It
requires MiSTer main `MiSTer_20260823` or newer; run `Scripts` → `update`
before installing the core.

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
