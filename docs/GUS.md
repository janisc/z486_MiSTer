# Gravis UltraSound on z486: how it is hosted

A technical note for anyone who wants the same in another z486 tree, the stock core included.
The user's side comes first; the README has the short form.

## Using it

Yes, as an experiment, since release 11, and off by default. Since release 22 it needs the
SDRAM module, which holds its sample memory as on ao486; without a module the menu line is
hidden and the card is not there. Switch `Gravis UltraSound` to `On` on the OSD's Audio & Video
page and the card is at the usual place: port 240h, IRQ 7, DMA 7, 1 MB of sample memory, so
`SET ULTRASND=240,7,7,7,7` in AUTOEXEC.BAT. The Sound Blaster stays at 220h, IRQ 5, DMA 1 and 5,
so one disk can serve both. The card is xolod79's GF1 model from the GUS branch of ao486_MiSTer,
unchanged. Gravis's own software (ULTRINIT, the patch set for MIDI, the players) is not
included; the old-software archives carry it, and the Future Crew demo disk of the 0MHz
collection comes with a set. The resources are fixed: a program that insists on another IRQ,
another DMA channel or an 8-bit DMA channel should be pointed at the Sound Blaster instead. Not
tried yet: a game that uses an SVGA mode and the GUS at the same time; the fork's own test
program for that combination is clean.

## Credit

The Gravis UltraSound here is xolod79's work: the GF1 chip model `gf1.v` and the register glue
come from the GUS branch of his ao486_MiSTer fork
(https://github.com/xolod79/ao486_MiSTer, commit `98374e4`; since merged into MiSTer-devel's
ao486). `src/soc/sound/gus/gf1.v` is his file, unchanged. Since release 22 the sample memory is
driven by ao486's SDRAM controller for the card (`rtl/soc/gus/sdram.sv`, Sorgelig's), as
`gus_sdram_ctrl.sv`. What this tree adds is the wrapper that lets the chip wait for a memory
that is not its own, which carried the card from release 11 to 21, when the SDRAM was taken.

## The problem

In ao486 the main memory is the HPS DDR3, and the GUS owns the SDRAM module for its megabyte of
sample memory, through a dedicated controller that answers within a few clocks. In z486 up to
20261222 the SDRAM was the main memory, and the FPGA's block RAM was no way out either: the
DE10-Nano build has about 85 KB of it left, and a GUS needs 256 KB at the very least. So from
release 11 to 21 the card's memory lived in the HPS DDR3, on a port shared with other masters,
and the wrapper below made the chip wait for it. Since z486 20261228 the main memory is in the
DDR3 and the SDRAM module is free; release 22 gives it to the card, as ao486 does. The wrapper
stays: it is what makes the chip safe behind any memory, and the SDRAM sits on another clock.

## The idea

The GF1 model is a single synchronous block on the system clock. Its own 9.8784 MHz chip clock
is not a clock in the FPGA sense: it is an input signal that the model samples, and all of the
chip's sequencing (the voice slots, the DRAM cycles) advances on the levels of that signal. The
wrapper generates it.

The model asks for sample memory at two fixed phases of the chip clock: one for the CPU side
(peek, poke, DMA) and one for the voice being played, the latter in every voice slot. It then
expects the data some phases later.

So the wrapper holds the chip clock from the moment the model raises its memory request until
the memory has answered, and delivers the transitions it withheld afterwards at a faster rate.
For the chip, the memory answers instantly. For the listener, the chip still makes its nominal
number of clock transitions per second, because none is lost, only postponed by a fraction of a
microsecond. The memory can then be anything with a request and an acknowledge: a shared port,
a slow bus, memory behind an arbiter.

In numbers, at 85 MHz: a chip clock level nominally lasts 4.3 system clocks. A level may be as
short as two system clocks while catching up (the model runs with shorter ones in ao486 at 30
MHz). One voice slot is sixteen chip clocks, about 138 system clocks, with one voice access and
at most one CPU access, so there is room to repay a memory latency of some tens of clocks per
slot. Longer stalls are carried over: up to 255 transitions (about 13 microseconds) are
remembered.

### What the held clock asks for: an access waits for the memory cycle

The first version of the wrapper (the build of 2026-10-03) only held the clock. That was not
enough, and the reason is worth knowing before changing anything here.

The model's phase ring is level driven, like the latches of the chip it was drawn from, and
neighbouring phases overlap: each phase signal stays on during the first half of the next one. In
a running chip an overlap lasts 50 ns. With the clock held it lasts as long as the hold.

One overlap matters. `clk_sel[9]` ends a CPU access to the sample memory (it sets
`dram_pp_state`, which releases the bus), and it is still on during the first level of
`clk_sel[10]`, the voice's memory cycle, which is where the wrapper holds the clock in every
voice slot. The request flag of the CPU access, `dram_io_pp`, is only cleared four phases later.
So for the length of the voice's memory cycle the model is in the state "a CPU access is being
completed". A new access to the DRAM port (3x7) that arrives in that time is completed on the
spot, by the condition that belonged to the previous one: a peek returns the previous byte, and a
poke is not written at all.

How long the window is open depends on the memory. A DDR3 read takes about a dozen clocks, and
no CPU gets from one DRAM access to the next that fast, since the address register has to be
written in between. Only a poke followed immediately by a peek fits, with voices playing. But in
this fork the line fetcher of the SVGA framebuffer modes takes the port for a few hundred clocks
once per video line, and then "write the address, read the byte" fits too. Measured on the first
version, with VBE mode 101h on screen: about 1.6 % of the reads of the card's memory returned the
byte of the previous address, one per video line. In text and VGA modes, where the fetcher rests,
nothing was wrong, which is why Second Reality and the module players sounded right.

Voice register accesses are not affected: the model latches their register number at
`clk_sel[4]` and their data before `clk_sel[9]`, and a write that arrives in the overlap is put
off to the next round, not dropped. DMA transfers are not affected either; the model already ends
those on an edge (the model's own DMA read strobe had a level-sensitivity of its own, fixed in
release 16: see "What was tested").

The cure is in the wrapper, and `gf1.v` stays as it is: an I/O strobe is passed on to the model
only while the model is outside its memory cycles (`dram_access` low). An access that arrives
during one is kept (`read_due`, `write_due`) and the bus is held with `io_wait`; the strobe
follows when the cycle is over, in the phase after it, where a real chip would see it too. The
common case costs nothing: a strobe that arrives outside a memory cycle goes through in the same
clock as before.

## The pieces

| File | Role |
|---|---|
| `src/soc/sound/gus/gf1.v` | xolod79's GF1 model, unchanged |
| `src/soc/sound/gus/gus.sv` | Wrapper: register glue as in ao486's `gus.v`, the chip clock generator with hold and repay, the gate that keeps I/O strobes out of the chip's memory cycles, and the memory port |
| `src/soc/sound/gus/gus_sdram.sv` | Since release 22: the megabyte in the SDRAM module, the adapter from the memory port below to ao486's controller |
| `src/soc/sound/gus/gus_sdram_ctrl.sv` | ao486's SDRAM controller for the card (Sorgelig's), renamed, the refresh interval a parameter |
| `src/soc/sound/gus/gus_spram.v` | The small block RAM the model instantiates for its voice state (`spram`), in Verilog |
| `tests/tb_gus.sv`, `tests/gus_sim_prep.py`, `tests/gus_sdram_sim_prep.py` | Testbench with an SDRAM chip model, and two scripts that make simulation copies: of `gf1.v` with all registers starting at zero, of the controller with its data bus driven from a register (Icarus does not take `inout reg`) |

### The memory port of `gus.sv`

```
mem_req    held, with everything below stable, until mem_ack
mem_we     write
mem_word   16-bit access: both bytes at mem_addr (even); otherwise one byte, taken from mem_wdata[7:0]
mem_addr   20 bits, byte address within the megabyte
mem_wdata  16 bits
mem_rdata  the 16-bit word that contains the addressed byte (low byte = even address), valid with mem_ack
mem_ack    one clock
```

This is the whole contract. Any memory that honours it will do. With `enable` low the wrapper
makes no requests at all.

### The SDRAM side (release 22 on)

`gus_sdram.sv` puts byte `a` of the megabyte at byte `a` of the module (bank 0) and hands each
request to ao486's controller: a rising edge on its read or write line, then the controller's
`ready`. Seen from the chip, a read takes 7 clocks of 45 MHz (155 ns), the bridge both ways
included, and a read of the word read last 4 (the controller keeps that word); a refresh in
between could add a few, but in the bench no request waited longer than 7. The controller and the module run on `clk_sys` at 90 MHz, the rate the
controller is made for (CAS latency 2, the module's clock the inverse of `clk_sys` out of a DDIO
register); the chip runs on `clk_soc` at 45 MHz, and the bridge of release 21 carries the
requests across (see "Release 21"). The refresh interval is 333 clocks: the module is refreshed
at least every 7.6 microseconds, busy or idle, where it needs one every 7.8. Nothing else uses
the module, and the DDR3 port is back to the two masters it had before the card came:
`main_memory` and the line fetcher.

### The DDR3 side (releases 11 to 21)

`gus_ddr.sv` maps byte `a` of the megabyte to the 64-bit word at `BASE + a[19:3]`, byte lane
`a[2:0]`. `BASE` is word address `{4'h3, 8'hE0, 17'd0}`, byte address 3E00_0000h, below the SVGA
framebuffer at 3F80_0000h. Requests are registered when a transfer starts, so the model's
address logic is not on the port's paths. Reads and writes are held until the port accepts them
(Avalon-MM waitrequest). The word last read is kept and written through, so repeated reads
within the same eight bytes, which is what idle voices do, cost no bus cycle. A read that does go
to the bus takes about a dozen clocks when the port is free.

In this fork the DDR3 port already had two masters, the CPU's SVGA aperture path in
`main_memory` and the line fetcher of the native video output. The GUS is the third. The
fetcher wins while it owns the port, then the GUS for one beat, then `main_memory`; the GUS only
starts when nothing is in flight, and `main_memory` sees busy while the GUS is active. A GUS
request that meets a line fetch waits for all of it, a few hundred clocks; the chip clock stands
still that long and is repaid afterwards.

### What else changed

- `src/iobus_adapter.sv`: an `io_wait` input. The GF1 stretches some I/O cycles (it serves a
  peek or a voice register read at the right phase of its clock), the wrapper holds an access
  that arrives during a memory cycle, and the adapter had no way to wait. The byte's wait state
  is now held while `io_wait` is high. Tied to zero without the GUS.
- `src/system.sv`: registered select for 240h-24Fh and 340h-34Fh, the read data mux, DMA
  channel 7 (the controller had the channel, unconnected), `interrupt[7]`, the bridge between
  the clocks, the two instances in a generate block under the `ENABLE_GUS` parameter; since
  release 22 the SDRAM pins (up to release 21: the DDR3 mux).
- `z486_mister.sv`: OSD option `Gravis UltraSound` (status[117], default Off), shown and in
  force only when Main reports an SDRAM module (`sdram_sz`), the GUS added to the audio mix,
  `ENABLE_GUS(1'b1)`.

Resources as in ao486: `ULTRASND=240,7,7,7,7`. The Sound Blaster stays at 220h, IRQ 5, DMA 1/5.

## Doing the same in the stock z486

Since z486 20261228 the stock core leaves the SDRAM module unused, as this fork's release 22
found it. To add the GUS there:

1. Take the files of `src/soc/sound/gus/` (without `gus_ddr.sv`, which no longer exists) and the
   `io_wait` change to `iobus_adapter.sv`.
2. Wire `gus` and `gus_sdram` in `system.sv` as here, with the bridge if the chip runs on
   `clk_soc` and the SDRAM on `clk_sys`, and bring the SDRAM pins up to the top level.
3. Add the OSD option (hidden without a module), the mix term and `ENABLE_GUS` in the top level.

Nothing in the GUS path depends on this fork's video work, and the DDR3 port is not touched.
The gate in `gus.sv` comes along with the file and is needed there too: measured on a stock
build of 2026-10 with the first version of the wrapper and the memory in the DDR3, a poke
followed at once by a peek failed about 2 % of the time with voices playing.

## Release 21: on the 45 MHz SoC clock

Upstream z486 20261222 runs the SoC, the I/O bus with it, on a 45 MHz clock beside the 90 MHz
CPU clock. The chip moves there; its DDR3 adapter stays on the 90 MHz clock, with a bridge
between them (`system.sv`: a request is sampled once per 45 MHz cycle, the answer held until the
45 MHz side has seen it).

The wrapper delivers the chip clock's transitions with at least two system clocks between them
above 60 MHz, as before (23.5 ns at 85 MHz), and with one below: at 45 MHz one system clock is
22.2 ns, the same minimum half-period. With the spacing kept at 45 MHz the chip could catch up
after a memory wait at only 1.14 times its own rate; without it at 2.28 times, a little more
than the 2.15 of 85 MHz. `tests/tb_gus.sv` takes the clock rate as a parameter and passes at
both: at 45 MHz, with the port away 22 % of the time and waits of up to 40 clocks, the chip
clock keeps 19,756,998 transitions a second against the nominal 19,756,800.

Port accesses are slower than in release 20. The fork's test program `GUSSVGA` (in
[`tests/programs`](../tests/programs)) reads the card's memory through its ports for 20 seconds,
alone or beside a VBE picture whose memory it reads as well. On the release binary it gets
through 60 % of release 20's rounds with the picture, and 41 % with the card's ports alone, with
no errors in either; with the voices stopped the figures are the same, so the time goes into
the port accesses themselves. Every port access crosses the I/O bus, which runs at 45 MHz now
(upstream's change), and a read of the card's memory also crosses the bridge to the DDR3. Music
was not affected in what was tried: Second Reality played with the UltraSound from its first
screen to the end, listened to.

## Release 22: the sample memory in the SDRAM module

Upstream z486 20261228 moves the CPU's main memory into the HPS DDR3, behind
`ddr3_guest_backend`, and the SDRAM module falls idle. The card's DDR3 path of releases 11 to 21
would now have met the CPU's own traffic on the port, one request at a time, so a single read
could take from a dozen clocks to several hundred. Release 22 moves the megabyte into the SDRAM
module instead, with ao486's controller, and the card needs the module from now on, as on ao486.
The DDR3 port is back to two masters.

On the way there a different answer was built and tested on the card: the memory kept in the
DDR3 with a four-way cache of 8 KB in block RAM, each voice's next word fetched ahead, and a voice
read that waited at most 2 microseconds and then played a sample of silence (a direct-mapped
cache tried first made static: voices threw each other out of it). It worked, but it was a lot
of logic for what an unused module does plainly, and it is not in the release.

What the work turned up about Second Reality, the test piece for the card, holds for any build:
the demo starts its second song when one of its opening parts ends, and its player (STMIK) adds
the song's tempo to a counter that is never reset, so the second song's rows land on video frames
that depend on how fast the machine got through the opening parts. Every z486 build, release 21
and DOSBox differ from ao486 there, as two real PCs would. The opening song is the measure: in
pieces of 60 ms against a recording of ao486 MiSTer it was on the same video frame throughout on
every build tried, with the DDR3 path of release 21 and with the cache alike. The release binary,
with the memory in the SDRAM module, does the same: all 1,191 pieces that could be measured
clearly on the same video frame as on ao486, and no click or thump in the whole 14 minutes.

## Cost and timing (DE10-Nano, Quartus 17.1, 85 MHz)

| | without GUS | with GUS |
|---|---|---|
| ALMs | 38,034 (91 %) | 39,276 (94 %) |
| M10K blocks | 485 | 489 |
| DSP blocks | 41 | 42 |

The GF1 model alone synthesises to about 2,800 logic cells. The worst path inside the GUS logic
misses the 85 MHz period by about 1.2 ns at the slow corner: from the chip clock register into
the model's audio accumulators, a path the model has in ao486 as well, there against a 90 MHz
clock. The core's CPU paths miss by several nanoseconds in every build, with or without the GUS.

## What was tested

Simulation (`tests/tb_gus.sv`, Icarus Verilog). Since release 22 the bench runs the wrapper, the
clock bridge of `system.sv` and ao486's controller, the controller on a clock of twice the chip's,
against a model of the module's MT48LC16M16 behind the board (its clock 3 ns late, read data
5.4 ns after the edge and held 2.7 ns, 2 ns back to the FPGA) that also checks the order of the
commands, the CAS latency, the auto-precharge and the refresh interval:

- pokes and peeks of twelve addresses across the megabyte read back correctly, and the bytes sit
  where the chip's address says, in the module's 16-bit words;
- two 16-word DMA uploads on a 16-bit channel complete with the terminal count interrupt and the
  right bytes, and so does a 200-word one with fourteen voices playing;
- accesses in quick succession (a tight read-back, a poke followed at once by a peek, a tight
  upload), with the card idle and with fourteen voices playing: no error;
- the chip clock makes 19,755,219 transitions per second against a nominal 19,756,800 with
  fourteen voices playing; no request of the 159,442 waited longer than 7 clocks of 45 MHz; no
  command out of order, and at most 7.6 microseconds between two refreshes.

Up to release 21 the same tests ran against a memory model with random waitrequest (0 to 60 %)
and random read latency (1 to 40 clocks), the port taken away for 600 of every 2700 clocks. With
the first version of the wrapper the quick accesses failed there.

Hardware (DE10-Nano, the Future Crew demo disk with Gravis's software and `ULTRASND=240,7,7,7,7`):

- a small test program reads the four 256 KB banks back distinct (1 MB), uploads 4 KB over DMA
  channel 7 with every byte right, and receives the interrupt on IRQ 7; another pokes 64 KB
  through the DRAM port and reads it back twice;
- Second Reality with its Gravis UltraSound option plays through, with sound;
- Gravis's ULTRAMOD plays; PLAYMIDI and PLAYFILE behave as on the ao486 GUS core;
- the card together with an SVGA framebuffer mode: a stress program runs fourteen voices from
  different places of the card's memory, sets VBE mode 101h and for twenty seconds reads picture
  memory, card memory and voice registers back while the picture is shown. No mismatch (15 million
  picture bytes, 2 to 6 million card bytes per run), and the picture is bit-identical with and
  without the voices. A 4 KB DMA upload is correct with the SVGA mode on screen. This is the test
  that found the fault of the first version (see "What the held clock asks for");
- 2026-10-27: a 4 KB block written through the DRAM port and read back by a GUS-to-PC DMA on
  channel 7 (`GUSDMA.COM`, in the owner's test harness): release 15 returned 4,081 of 4,096 bytes
  wrong (each value about six times over, the stream behind) because the read strobe
  `cls9_dma_read` was level-sensitive within its clock slot; with xolod79's edge term from ao486
  (PR #237) in `gf1.v`, 0 of 4,096 wrong on four passes. Uploads were never affected. Release 16.
- 2026-12-30, the release 22 binary with the memory in the SDRAM module: the same programs (64 KB
  through the DRAM port fast and slow, the GUS-to-PC DMA, the banks, DMA upload and IRQ, the
  stress program beside VBE mode 101h four times) without a mismatch, and Second Reality as told
  under "Release 22".

## Known gaps

- The resources are fixed: 240h, IRQ 7, DMA 7. ao486 moves the GUS to IRQ 5 when the Sound
  Blaster is switched to IRQ 7; this tree does not yet.
- No recording: the card's inputs are not connected.
- The GUS audio crosses from the system clock to the audio clock like the other sound sources
  of the core, without a synchroniser.
- Since release 22 the card needs the SDRAM module. Tried only with the module of the owner's
  MiSTer; the core without a module (the menu line hidden) was not tried on hardware.
- No game that uses an SVGA mode and the GUS at the same time has been tried; the stress program
  stands in for one.
