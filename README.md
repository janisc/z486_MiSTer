# z486_MiSTer, native VGA output fork

This is a fork of [nand2mario/z486_MiSTer](https://github.com/nand2mario/z486_MiSTer).
The changes were written by an AI (Claude); the goals came from the repository owner,
who tested every build on real hardware. It changes what the MiSTer analog output
carries: the core's own raster, as a VGA card would send it, instead of the scaler's
fixed-mode picture.

## What you get

- **A VGA CRT monitor shows what a VGA card would show.** 31.5 kHz lines, 70 Hz in the
  400-line DOS modes and 60 Hz in 640x480, each mode's own dot clock and sync polarity,
  the picture where a real card puts it. One monitor adjustment fits every DOS mode, and
  there is nothing to switch on.
- **The SVGA modes come out of the analog port too.** 256 colours, 15/16-bit and 24-bit,
  up to 1024x768 at 60 Hz.
- **A 15 kHz TV or arcade monitor gets a real 15 kHz picture.** With `Analog output` set
  to `TV 15kHz`, 320x200 and 320x240 games are true 240p; text and the 640-wide modes are
  shown with every other row or interlaced.
- **HDMI works at the same time,** through the scaler as on every core.
- **Direct video gets exact pixel timing** in every mode, for a DAC or a scaler on the
  HDMI connector.
- **A Gravis UltraSound,** as an experiment and off by default.
- **Everything of upstream z486:** its CPU and x87, the shared folder, the CPU speed
  settings and its game fixes. The upstream README is at the end of this file.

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

The analog port and HDMI work at the same time. update_all can install the core and keep
it current; the FAQ below says how.

## What is new in release 19

- Built on z486 20261211: upstream's six-stage CPU with a second-level cache. Upstream's
  figures against 20261207: Quake +23 %, 3DBench +17 %, PC Player Bench +11 %, Doom +10 %,
  Norton SysInfo 6 % lower.
- Upstream's fixes come along: Command & Conquer, FastDoom with `-vsync`, Windows 95
  stability, and Windows NT 4.0 boots (not tried on the fork).
- `Border`, `FM mode` and `CPU Speed` go back to their defaults once. Set them again in the
  OSD and save.
- Take `boot0.rom` and `boot1.rom` from upstream's 20261211 release.
- Nothing moves on the screen: the fork's video and sound are release 18's.

Every release is in [CHANGELOG.md](CHANGELOG.md).

## Known limits

- **HDMI scaler filters do nothing.** The filters of the Video processing menu have no
  effect on this core; the picture is scaled with nearest neighbour. An integer `Scale`
  setting gives even pixels
  ([issue 6](https://github.com/janisc/z486_MiSTer/issues/6)).
- **Modes a CRT does not get:** 1280x1024 (HDMI shows it), the 16-colour modes at 1024x768
  and above, 800x600 in 24 bit, and UniVBE's own 640x350 and 640x400 15-bit modes. All of
  320x200, 640x400, 640x480 and 800x600 in 8, 15 and 16 bit, 640x480 in 24 bit and 1024x768
  in 8 and 15/16 bit work on both outputs.
- **Modes a TV does not get:** 800x600 and above, and UniVBE's 35 Hz modes. The screen
  turns dark green until the program returns to a mode the set can show.
- **Some HDMI displays refuse 70 Hz.** If HDMI stays blank, set `vsync_adjust=0` or `1`.
- **Three menu options of the stock core are gone:** `VSync`, `16/24bit mode` and
  `16bit format`. None is needed here: the analog port carries the real timing, and the
  pixel format is what the BIOS or the driver sets, as on a real card.
- **Two parts of the stock build are left out for room:** upstream's hardware debugger
  (`z486-dbg`) and the composite and S-Video encoder (`vga_mode=svideo` or `cvbs`).
- **The Gravis UltraSound has fixed resources** and has not been tried together with an
  SVGA game.
- **Games:** Aladdin stops with an XMS allocation error, as on the stock core. Leave Apache
  through its own menu: a reset while it runs loses space on its disk image.
- **When a program misbehaves,** try `CPU Pipeline: Compatible` on the OSD's Hardware page
  first.

The details are in [docs/DISPLAYS.md](docs/DISPLAYS.md) for the modes and in
[docs/TESTING.md](docs/TESTING.md) for the games.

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
Connect it to the analog output and make sure MiSTer.ini has `composite_sync=0`. Nothing
else: no multisync monitor, no OSD setting.

**Can I use HDMI instead of, or together with, the VGA output?**
Yes, both are always on. The raster has its real refresh rate, 70 Hz in the 400-line DOS
modes and 54 Hz in the BIOS's 800x600 modes. With `vsync_adjust=2` HDMI follows that rate,
which some displays refuse; with `vsync_adjust=0` (the MiSTer default) or `1` the scaler
converts to 60 Hz. The analog output is not affected.

**I want to play DOS games on a 15 kHz TV or arcade monitor. How?**
Set `Analog output` to `TV 15kHz` on the OSD's Audio & Video page, and keep
`composite_sync=1` in MiSTer.ini if the set wants its sync on one line, as SCART sets do.
The TV options appear in the menu while that output is selected:

- `TV picture`: `Native size` shows 200 rows as 200 lines, with a black band above and
  below; `Fill` stretches them to 240 lines.
- `TV H-position` and `TV V-position` centre the picture on your set.
- `TV hi-res modes`: text and the 640-wide modes with every other row (`Line drop`) or as
  two fields (`Interlace`), sharp but flickering.
- `TV frame rate`: `60 Hz` for consumer sets, which do not lock to VGA's 70 Hz; `Native`
  for arcade monitors and PVMs that do.

[docs/DISPLAYS.md](docs/DISPLAYS.md) has the details, and the scaler settings for a TV as
the alternative.

**I use a DAC on the HDMI connector (direct video). What do I need?**
`direct_video=1` in that ini, as for any core; the framework routes the raster to
the HDMI pins. For a VGA monitor on the DAC add `composite_sync=0`. If the same
ini serves other cores, `forced_scandoubler=1` keeps them at 31 kHz too; this core
ignores it, its raster is never below 31 kHz.

**I use a scaler (RetroTINK, OSSC) on the analog port or behind an HDMI-to-VGA adapter. What should I know?**
The signal is a VGA card's, with every mode on the VESA and IBM position since release 18,
so the scaler's PC presets apply. A RetroTINK 6X wanted one auto crop per mode here, saved
in its profile. [docs/DISPLAYS.md](docs/DISPLAYS.md) has what was found.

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
Yes, as an experiment, since release 11, and off by default. Switch `Gravis UltraSound` to
`On` on the OSD's Audio & Video page: port 240h, IRQ 7, DMA 7, 1 MB of sample memory, so
`SET ULTRASND=240,7,7,7,7` in AUTOEXEC.BAT. The Sound Blaster stays at 220h, IRQ 5, DMA 1
and 5, so one disk can serve both. Gravis's own software (ULTRINIT, the patch set, the
players) is not included. [docs/GUS.md](docs/GUS.md) has the rest.

**Which z486 is this built on?**
Release 19 is built on z486 20261211 (nand2mario main `26631b2`). The CPU is upstream's,
unchanged; the fork changes the video path and adds the sound card. Which upstream version
each release was built on is in [CHANGELOG.md](CHANGELOG.md).

**How is it tested?**
Every release binary is tried on real hardware before it goes out, with the fork's own DOS
test programs, an automatic launch check over a few dozen games, simulation and
measurements read back from the hardware. No release is run through every game, so reports
are welcome. [docs/TESTING.md](docs/TESTING.md) has the methods, the games and the record
of each release.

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
Three fixes have gone out. In December 2026 the first picture dot of 800x600, three
register corrections in the VGA block and the Audio Boost fix were offered as pull
requests: ao486 merged them (MiSTer-devel/ao486_MiSTer #257, #258 and #259), at z486 they
are open (nand2mario/z486_MiSTer #134, #135 and #136). The native video output itself:
maybe. This started as an experiment and we are happy with the result, but more
testing by more people is needed first. Do not wait for pull requests: the code is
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
