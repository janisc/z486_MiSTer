# Displays: VGA monitors, HDMI, TVs, direct video and scalers

The settings for each display are in the [README](../README.md)'s quick start. This document
has the reasons, the options and what was found with the displays tried.

## A VGA monitor on the analog port

Connect it to the analog output and make sure MiSTer.ini has `composite_sync=0`.
Nothing else. The core puts real VGA timing on that port, 31.5 kHz with separate
horizontal and vertical sync, which is what any VGA monitor from 1987 on accepts;
the framework's composite sync option would merge the two syncs, and many PC
monitors do not take that. There is no multisync requirement and no OSD setting.

## HDMI instead of, or together with, the analog port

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

### The stock core's VSync option

The question was: the stock core has a VSync option with 60 Hz and Variable; it is gone here
and my HDMI display shows no picture. Why, and what can I do?

That option retimed the core's own dot clock to make the raster 60 Hz. That gives
a 27 kHz line rate, which no VGA monitor accepts, so it has no place when the
analog port carries the real timing. `vsync_adjust=0` in MiSTer.ini gives the HDMI
output the same fixed 60 Hz, by frame conversion in the scaler, and the CRT keeps
its real 70 Hz.

## A 15 kHz TV or arcade monitor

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

## Direct video: a DAC on the HDMI connector

`direct_video=1` in that ini, as for any core; the framework routes the raster to
the HDMI pins. For a VGA monitor on the DAC add `composite_sync=0`. If the same
ini serves other cores, `forced_scandoubler=1` keeps them at 31 kHz too; this core
ignores it, its raster is never below 31 kHz.

### A scaler with a direct-video input

A scaler that takes MiSTer's direct video digitally, a RetroTINK 4K for one, is set up like
the DAC: `direct_video=1`. It receives the raster pixel for pixel, and the framework tells
it the picture's size and place, as on every core. I do not have such a scaler, so reports,
measurements and any help are welcome. A user runs the
fork on a RetroTINK 4K ([issue 3](https://github.com/janisc/z486_MiSTer/issues/3)): the
picture is there, and the scaler's automatic crop starts three dots late, so the left edge
wants a crop set by hand. The picture sits in the signal where the core says it does,
measured three ways; why the crop differs is open.

## A scaler on the analog port or behind an HDMI-to-VGA adapter

For MiSTer this is no set-up of its own: the scaler takes the place of the monitor on the
analog port or behind the DAC, and the settings are that port's. What follows is what a
RetroTINK 6X needed on its own side.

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

## Which modes do not work on the CRT

A full VBETEST sweep of every VBE mode found these limits. 1280x1024 loses the CRT: this
BIOS runs it interlaced from a 36 MHz clock, below 30 kHz (HDMI shows it). 1024x768 in 8 and
15/16 bit works at 60 Hz (48 kHz): the core gives the ET4000's clock index 2 the 65 MHz a
real 1024x768 board has, for these framebuffer modes only. Since release 14 those 65 MHz
pixels are exact; before, their widths alternated between one and two clocks of the core's
85 MHz, which showed as stair steps on one-pixel lines. The 16-colour
modes above 64 KB per plane, 1024x768 and 1280x1024, stay at 32.5 MHz (below 30 kHz) and
also repeat the picture vertically: the legacy VGA memory is four 64 KB planes, as in stock
and ao486. 800x600 in 24 bit is beyond the analog port: its three dots a pixel would need 120 MHz. UniVBE's own
640x350 and 640x400 15-bit modes program a halved dot clock and run at 15.7 kHz; the BIOS's
15-bit modes are fine. Everything at 320x200, 640x400, 640x480 and 800x600 in 8, 15 and 16
bit, and 640x480 in 24 bit, works on both outputs. One VBETEST screen is off by design: its
24-bit horizontal scroll walks a 1360-pixel-wide buffer sideways by single pixels, which
three bytes per pixel and a start address counted in four-byte units cannot express; the
CRT snaps to 2.67-pixel steps and HDMI shows the window displaced. No program scrolls a
banked 24-bit buffer that way.

## Settings that differ from the stock core's Audio & Video menu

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
