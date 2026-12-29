# Gravis UltraSound on z486: how it is hosted

A technical note for anyone who wants the same in another z486 tree, the stock core included.
The user's side comes first; the README has the short form.

## Using it

Yes, as an experiment, since release 11, and off by default. Switch `Gravis
UltraSound` to `On` on the OSD's Audio & Video page and the card is there at the
usual place: port 240h, IRQ 7, DMA 7, 1 MB of sample memory, so
`SET ULTRASND=240,7,7,7,7` in AUTOEXEC.BAT. The Sound Blaster stays at 220h, IRQ 5,
DMA 1 and 5, so one disk can serve both. The card is xolod79's GF1 model from the GUS
branch of ao486_MiSTer, with one output added in release 22; what is new is where its memory
lives, in the HPS DDR3. When the card came in, the SDRAM was z486's main memory; since z486
20261228 the main memory is in the DDR3 as well, and no SDRAM module is needed (this note
explains how the card is hosted, and how to do the same in the stock core). Gravis's own software (ULTRINIT, the
patch set for MIDI, the players) is not included; the old-software archives carry it,
and the Future Crew demo disk of the 0MHz collection comes with a set. The resources
are fixed: a program that insists on another IRQ, another DMA channel or an 8-bit DMA
channel should be pointed at the Sound Blaster instead. Not tried yet: a game that
uses an SVGA mode and the GUS at the same time; the fork's own test program for that
combination is clean.

## Credit

The Gravis UltraSound here is xolod79's work: the GF1 chip model `gf1.v` and the register glue
come from the GUS branch of his ao486_MiSTer fork
(https://github.com/xolod79/ao486_MiSTer, commit `98374e4`; since merged into MiSTer-devel's
ao486). `src/soc/sound/gus/gf1.v` is his file; release 22 adds one output, `dram_voice`, which
marks the memory access that is a voice's read (the model's behaviour is untouched). What this
tree adds is a different way of giving the chip its sample memory, so that it fits a core whose
SDRAM is taken.

## The problem

In ao486 the main memory is the HPS DDR3, and the GUS owns the SDRAM module for its megabyte of
sample memory, through a dedicated controller that answers within a few clocks. In z486 up to
20261222 the SDRAM was the main memory (since 20261228 the core does not use it at all, and the
card's memory stays in the DDR3, so the card needs no module either). The FPGA's block RAM is no
way out: the DE10-Nano build has about 85 KB of it left, and a GUS needs 256 KB at the very
least.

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
| `src/soc/sound/gus/gus_ddr.sv` | The megabyte in the HPS DDR3: single 64-bit beats, the last word read is kept |
| `src/soc/sound/gus/gus_spram.v` | The small block RAM the model instantiates for its voice state (`spram`), in Verilog |
| `tests/tb_gus.sv`, `tests/gus_sim_prep.py` | Testbench, and a script that makes a simulation copy of `gf1.v` with all registers starting at zero |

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

### The DDR3 side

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
  channel 7 (the controller had the channel, unconnected), `interrupt[7]`, the DDR3 mux, the two
  instances in a generate block under the `ENABLE_GUS` parameter.
- `z486_mister.sv`: OSD option `Gravis UltraSound` (status[117], default Off), the GUS added to
  the audio mix, `ENABLE_GUS(1'b1)`.

Resources as in ao486: `ULTRASND=240,7,7,7,7`. The Sound Blaster stays at 220h, IRQ 5, DMA 1/5.

## Doing the same in the stock z486

The stock core has one DDR3 master after boot, the SVGA aperture path of `main_memory`. To add
the GUS there:

1. Take the four files of `src/soc/sound/gus/` and the `io_wait` change to `iobus_adapter.sv`.
2. Wire `gus` and `gus_ddr` in `system.sv` as here, with a two-way mux on the DDR3 port instead
   of the three-way one: the GUS when `gus_active`, otherwise `main_memory`; `start_ok` is "no
   `main_memory` transfer in flight", and `main_memory` sees busy while `gus_active`.
3. `main_memory`'s aperture read must hold its request until the port accepts it. In the stock
   core it samples busy in one cycle and pulses the read in the next, which loses the read when
   another master, or the bridge itself, makes the port busy in between. This fork fixed that
   when it added its second master; the same fix is in upstream pull request #97.
4. Add the OSD option, the mix term and `ENABLE_GUS` in the top level.

Nothing in the GUS path depends on this fork's video work. The stock core has no line fetcher, so
the long waits described above do not occur there: the card only ever waits for single beats of
`main_memory`. Measured on a stock build with the first version of the wrapper: no wrong read
with an SVGA mode on screen, but a poke followed at once by a peek failed there as well, about
2 % of the time with voices playing. So the stock core needs the gate too. It is part of `gus.sv`
and comes along with the file; it is what makes the wrapper safe behind any memory, however slow.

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

## Release 22: a sample cache, and voices that hardly ever wait

Upstream z486 20261228 moves the CPU's main memory into the HPS DDR3, behind
`ddr3_guest_backend`. The card's megabyte at 3E00_0000h now reaches the DDR3 through the
backend's pass-through port, one request at a time and between the CPU's own traffic, so a single
read can take anything from a dozen clocks to several hundred. With the held chip clock of
releases 11 to 21 every voice read waited for all of it. Release 22 changes `gus_ddr.sv`, and
adds one output to `gf1.v` (`dram_voice`, the voice read of a slot):

- **A cache:** four-way set-associative, 1024 words of eight bytes in block RAM (12 M10K). The
  set number mixes in higher address bits, so samples that start on aligned addresses spread over
  the sets.
- **Fetched ahead:** every voice read asks for the word the voice will need next, the next one
  in the second half of a word and the previous one in the first half (a voice can play
  backwards), through a queue of eight.
- **A voice waits at most 2 microseconds:** a voice read whose word is not in the cache waits for
  it, fetched before anything else, for at most 180 clocks of 90 MHz. Then it is answered with
  silence and the word is there the next time. The chip can make up 13 microseconds, so it never
  falls behind on a voice read.
- **Transfers stay exact:** a DMA or DRAM-port read that misses waits for the DDR3 however long
  it takes; a write goes to the DDR3 and drops the word from the cache.

A direct-mapped cache came first. In Second Reality the voices whose words shared a set threw
each other out every frame, every such miss became a sample of silence (about three million in
two minutes) and the owner heard static. With four ways and the short wait the count was 0 for
the whole demo.

Release builds have this one way of reading the memory. Test builds (`Z486NV_GUS_DIAG`, see
[HOW_IT_WORKS.md](HOW_IT_WORKS.md)) add a menu switch `GUS sample memory` with two more for
comparison, the same cache with every miss waiting and release 21's single kept word, and
counters on ports 2DEh/2DFh that `tests/programs/GUSDIAG` prints.

Measured on the card, Second Reality from start to end on a test build with this logic: no
chip-clock transition lost, at most 20 owed at a time, the longest wait 45 cycles of 45 MHz, no
voice read answered with silence. On the release binary: the opening song against a recording of
ao486 MiSTer, in pieces of 60 ms, all 1,154 that could be measured clearly on the same video
frame. The demo's second song does not compare this way: the player starts it when an opening
part ends and adds its tempo to a counter that is never reset, so its rows land on frames that
depend on how fast the machine got through the opening parts. Every z486 build, release 21 and
DOSBox differ from ao486 there, as two real PCs would; the opening song shows that the card plays
what the player writes, on time, in all three ways of reading the memory.

Port accesses: on the release binary `GUSSVGA` gets through 79 to 83 % of release 21's rounds,
with no errors; on one test build the three ways of reading the memory came within 1.5 % of each
other. The time goes into the I/O bus and the DDR3 port that the card now shares with the CPU's
memory, not into the cache. A player that uploads its samples through the ports takes a little
longer to start: from Enter to Second Reality's first note it is 1.8 to 2.4 seconds more than on
ao486 MiSTer, where release 21 took 1.2 seconds more (the demo's loading counts in that too).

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

Simulation (`tests/tb_gus.sv`, Icarus Verilog), against a memory model with random waitrequest
(0 to 60 %) and random read latency (1 to 40 clocks):

- pokes and peeks of twelve addresses across the megabyte read back correctly, and the bytes sit
  where the chip's address says;
- a 16-word DMA upload on a 16-bit channel completes with the terminal count interrupt and the
  right bytes;
- the chip clock makes 19,757,985 transitions per second against a nominal 19,756,800 while the
  memory is slow;
- accesses in quick succession (a tight read-back, a poke followed at once by a peek, a tight
  upload) with fourteen voices playing and with the port taken away for 600 of every 2700 clocks,
  and a 200-word DMA upload on that busy port: no error. With the first version of the wrapper
  the first three fail.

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

## Known gaps

- The resources are fixed: 240h, IRQ 7, DMA 7. ao486 moves the GUS to IRQ 5 when the Sound
  Blaster is switched to IRQ 7; this tree does not yet.
- No recording: the card's inputs are not connected.
- The GUS audio crosses from the system clock to the audio clock like the other sound sources
  of the core, without a synchroniser.
- A voice whose word is not in the cache after 2 microseconds plays one sample of silence. On
  the card that never happened in Second Reality; a program that plays many long samples at
  once while the CPU keeps the DDR3 busy could meet it.
- Port accesses are slower than in release 21 (see "Release 22"); a program that streams
  samples through the ports while it plays has not been tried.
- No game that uses an SVGA mode and the GUS at the same time has been tried; the stress program
  stands in for one.
