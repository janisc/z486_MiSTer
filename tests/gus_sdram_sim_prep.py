#!/usr/bin/env python3
"""Make a copy of gus_sdram_ctrl.sv that Icarus Verilog takes: ao486's controller declares its data bus
as `inout reg`, which Quartus accepts and Icarus does not. The copy drives the bus from a register of its
own instead; nothing else changes.

  python3 gus_sdram_sim_prep.py ../src/soc/sound/gus/gus_sdram_ctrl.sv /tmp/gus_sdram_ctrl_sim.sv
"""
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
s = open(src, encoding="utf-8").read().replace("\r\n", "\n")
s, n1 = re.subn(r"inout  reg \[15:0\] SDRAM_DQ,", "inout      [15:0] SDRAM_DQ,", s)
s, n2 = re.subn(r"^(\s*)SDRAM_DQ <=", r"\1SDRAM_DQ_r <=", s, flags=re.M)
s, n3 = re.subn(r"^assign SDRAM_CKE  = 1;", "reg [15:0] SDRAM_DQ_r;\nassign SDRAM_DQ = SDRAM_DQ_r;\nassign SDRAM_CKE  = 1;", s, flags=re.M)
if (n1, n3) != (1, 1) or n2 != 2:
    sys.exit("gus_sdram_sim_prep: the controller does not look as expected (%d %d %d)" % (n1, n2, n3))
open(dst, "w", encoding="utf-8", newline="\n").write(s)
print("%s: data bus driven from SDRAM_DQ_r" % dst)
