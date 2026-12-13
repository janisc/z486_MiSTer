# Where the picture sits: the sync, the position and the edges

For developers, and for anyone who wants to know why a picture moved between releases. These
are the accounts of releases 17 and 18, where the picture's place against the sync and the
edges of the raster were corrected. The measurements behind them are in
[../builds/BUILDS.md](../builds/BUILDS.md); how each was checked is in [TESTING.md](TESTING.md).

## Release 17: the gap after the sync (issue #2)

Where the picture sits against the sync pulse on the analog output. A CRT sets its
black level in the short gap after the horizontal sync, and in the 320-pixel EGA and
CGA modes and in 40-column text the core left only 0.68 us there, where a real card
leaves 1.27 us. A monitor that samples for longer than that takes the left edge of the
picture for black, and whole colours drop out or dim with whatever the game draws
there. That is the likely cause of issue #2 (Jill of the Jungle in EGA without its
blue, Commander Keen losing red as its map scrolled). Other monitors never showed the
fault, the test monitor here among them, so the word of a monitor that did is still to
come; HDMI was not affected. Every mode was in fact a little early: 7 dots in the
640-dot graphics modes, 8 in text, 15 and 17 in the 40-column modes, because the raster
opens its picture window one character before the line wrap and the delay that stands
in for a real card's pixel pipeline did not count that. Now the picture starts 144 dots
after the sync's leading edge in every graphics mode and 162 in text, as IBM's register
sets intend, and the 24-bit mode moved 8 pixels left to its real place beside the other
640x480 modes. On a CRT every mode sits about 3 mm further right than before, the
320-pixel EGA and CGA modes twice that, so the monitor's horizontal position may want
one touch; EGA 320x200 games now line up with mode 13h games. The picture through the
HDMI scaler is unchanged, and so is the TV output, which cuts the picture out of the
raster and places it by its own timing. Nothing in the settings resets.
`tests/tb_vga_porch.sv` checks the sync width, the gaps and the picture window for
each BIOS mode.

Release 17's entry said of issue #2 that the word of a monitor that showed the fault was
still to come. It came the same evening: the reporter's monitor shows every colour with
release 17.

## Release 18: every mode on the VESA and IBM position (issue #3)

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

## Release 18: 800x600 is complete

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

## Release 18: 1024x768 over direct video

**1024x768 over direct video.** Since release 14 an HDMI-to-VGA adapter gave a VGA monitor
no picture in this mode and a scaler a noisy one, while the analog port was clean. The
logic on the pixel clock had only been checked for 14 MHz by the timing analysis and was
good for 61; 1024x768 runs it at 65 and the 24-bit mode at 75. The clock is now constrained
for its fastest rate, and the logic is good for over 100 MHz.

## What a user noticed in release 18

What you will notice: on a CRT, text and the 640-dot modes sit about 3 mm further right
than with release 17, mode 13h and the EGA and CGA 320x200 games twice that, and those
games now line up with the DOS prompt; the monitor's horizontal position may want one
touch. A scaler on the analog port or behind an HDMI-to-VGA adapter needs its crop set once
more, since every picture moved; [DISPLAYS.md](DISPLAYS.md) has what a RetroTINK needed. The picture
through the HDMI scaler does not move, and neither does the TV output. Nothing in the
settings resets. The boot ROMs are upstream's as before, those of its 20261207 release.
