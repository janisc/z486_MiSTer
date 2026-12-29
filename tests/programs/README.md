# DOS test programs

Small DOS programs written while this fork's video output and its Gravis UltraSound were built
and checked. Each one is a single NASM source that becomes a `.COM` file. The comment block at
the top of a source says what the program shows, how to call it and how to read its output;
this page only lists what there is.

Most of them need nothing but a VGA, so they run on a real PC, on another core and in an
emulator as well. That is what they are for: running the same program on two machines and
comparing what it prints or draws.

## Building

```
python build.py
```

needs [NASM](https://www.nasm.us/) on the PATH (`--nasm PATH` names another one, `--out DIR`
another output folder). The `.COM` files and `LINES4.IMG` land in `build/`. A single program
is `nasm -f bin -o NAME.COM name.asm`.

To use them on a MiSTer, copy the `.COM` files onto a disk image the core mounts, or into the
core's shared folder if it has one.

## The programs

### Where the picture is and how big it is

| Program | What it shows | Needs |
| --- | --- | --- |
| `DOTMODE` | Sets any BIOS or VBE mode and draws a frame on the picture's outermost pixels, a cross and rulers, then holds it. Options draw a pixel-counting staircase, set Mode X, or give 1024x768 VESA's timing. On this fork it also prints the dot-clock PLL's status. | VBE, 386 |
| `SETMODE` | Sets a mode and holds it until a key is pressed. | VBE, 386 |
| `VGATIME` | A frame on the edges of four standard modes, and the horizontal timing the VGA is programmed with. | VGA, 386 |
| `DVBOX` | A solid white rectangle exactly as large as the mode's picture, for measuring where the picture sits in a video stream. | VGA |
| `LINES4` | Four one-dot lines at each side edge, in text, 320x200 and 640x480: does a display or a scaler show the whole width? | VGA |
| `LINES4.IMG` | The same as a bootable floppy image; the boot sector is the whole program, no DOS needed. | VGA |
| `FIRSTDOT` | Is the first column of an 800x600 picture on the screen? Modes 102h and 103h. | VBE |
| `EDGECOLS` | Four one-pixel lines at each side edge of any VESA mode (default 10Eh, 320x200 with 16 bits): are the first and the last column on the screen? `Z` also sets CRTC 16h to 0: is the top row still whole? | VBE, 386 |
| `RANGE` | Which part of 0..255 reaches the screen: tells a full-range video path from a limited one (a DAC, a scaler, a capture device). | VBE with 24 or 16 bits, 386 |

### What the VGA and the SVGA do

| Program | What it shows | Needs |
| --- | --- | --- |
| `VGA3` | Three things every IBM-compatible VGA does, each with PASS or FAIL. | VGA, 8086 |
| `STATTEST` | Vertical retraces and display-enable edges per second on port 3DAh in text mode, mode 13h and mode 101h: the frame rate and line rate a program sees. | VGA, VBE, 386 |
| `MODEDUMP` | VBE's mode information and the CRTC, sequencer, attribute and graphics registers the BIOS leaves behind. | VBE, 386 |
| `VRAMTEST` | Banked video memory written and read back, once through VBE function 4F05 and once through the ET4000's segment register. | VBE; second pass ET4000, 386 |
| `DISPTEST` | 640x480 with 256 colours: was the memory cleared, colour bars through the banks, a palette ramp. | ET4000, 386 |
| `DISP24` | 640x480 true colour: a gradient through the banked window. | VBE, 386 |
| `DISP10D` | 320x200 with 15 bits: is the picture line-doubled? | ET4000, 386 |
| `DACCMD` | The DAC's command register (the hidden register behind port 3C6h) in a list of VESA modes. | VBE, 386 |

### Gravis UltraSound

The card is expected at 240h, IRQ 7, DMA 7 (`ULTRASND=240,7,7,7,7`).

| Program | What it shows |
| --- | --- |
| `GUSTEST` | The memory banks, a DMA upload and the interrupt. |
| `GUSMEM` | 64 KB written and read back through the DRAM port, fast and slow. |
| `GUSDMA` | Card memory read back to the PC over DMA. |
| `GUSSVGA` | The card's voices, the SVGA picture memory and the picture fetch all at work together. On z486 they share one memory port. |
| `GUSDIAG` | Test builds of this fork only (built with `Z486NV_GUS_DIAG`; a release has no such ports): how long the card's chip clock waited for its sample memory, whether it fell behind, and how the sample cache did. `C` clears the counters. |

### Sound

| Program | What it does |
| --- | --- |
| `MIXFULL` | Sets the Sound Blaster 16 mixer to full volume. |
| `SYNTH` | Chooses the mt32-pi's synthesizer engine with its SysEx message (MPU-401 at 330h). |

### CPU

| Program | What it shows |
| --- | --- |
| `FPUTEST` | x87 instructions one by one, to find the one that fails under a memory manager's V86 mode. |
| `SMCTEST` | Self-modifying code as Borland's 8087 emulation glue does it. |

### Other

| Program | What it does |
| --- | --- |
| `DOTSTAT` | Prints the status of this fork's dot-clock PLL (ports 2D8h to 2DDh). Only meaningful on this fork. |
| `REBOOT` | A warm restart through the BIOS, as Ctrl-Alt-Del does. |

## Licence

The programs are under the BSD 2-Clause licence in [LICENSE.txt](LICENSE.txt), like the fork's
own hardware sources. `sysctl_probe.asm` in this folder is upstream z486_MiSTer's and is not one
of them.
