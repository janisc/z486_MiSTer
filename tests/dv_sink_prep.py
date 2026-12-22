r"""Build tb_dv_sink.sv: what a direct-video device receives, checked against what MiSTer tells it.

The bench runs the shipped source text, not a copy of it: this script cuts the pieces that are
not modules of their own out of the files they live in and wraps them, so a change in any of
them is in the next run. It stops with a message when a piece is no longer where it was.

  from z486_mister.sv   the output stage between the VGA block and the framework (video_cleaner,
                        gamma, the dot-clock FIFO, CLK_VIDEO / CE_PIXEL)        -> module gen_core_out
  from sys/sys_top.v    sync_fix and csync (modules, as they are), and the direct-video stage
                        that makes the HDMI stream's DE from the hsync           -> module gen_dv_stage
  from tests/tb_vga_porch.sv   the VGA block's ports, the port tasks and the register tables

Usage (from the tests folder, like the other benches):
  python3 dv_sink_prep.py obj_dir/dv_sink
  verilator --binary --timing -Wno-fatal -O3 --x-assign fast --x-initial fast --Mdir obj_dir/dv_sink \
      --top-module tb_dv_sink obj_dir/dv_sink/tb_dv_sink.sv ../src/soc/vga.v ../src/soc/dotclk_ce.v \
      ../src/soc/dot_resync.v ../src/common/dpram.v ../sys/video_cleaner.sv ../sys/gamma_corr.sv \
      ../sys/video_freak.sv ../sys/math.sv ../sys/scanlines.v ../sys/osd.v ../sys/hps_io.sv -o Vtb_dv_sink
  ./obj_dir/dv_sink/Vtb_dv_sink          (about three minutes)
"""
import io, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else os.path.dirname(here)
out_dir = sys.argv[1] if len(sys.argv) > 1 else "obj_dir/dv_sink"


def read(rel):
    return io.open(os.path.join(root, rel), encoding="utf-8", errors="replace").read().replace("\r\n", "\n")


def cut(text, first, last, what, include_last=True):
    a = text.find(first)
    if a < 0:
        sys.exit(f"dv_sink_prep: {what}: start not found: {first!r}")
    b = text.find(last, a)
    if b < 0:
        sys.exit(f"dv_sink_prep: {what}: end not found: {last!r}")
    return text[a:b + (len(last) if include_last else 0)]


# ---- the core's output stage
top = read("z486_mister.sv")
core_out = cut(top, "// ao486 runs the raw VGA stream through the MiSTer helper blocks",
               "assign VGA_DISABLE   = 1'b0;", "the output stage in z486_mister.sv")
# the raster's clock (the VGA block's clk_vga = clk_sys in the fork): the bench runs at it, and the output
# stage names it since z486 20261222 (the strobe gate)
m = re.search(r"^localparam CLOCK_RATE_HZ = ([0-9_]+);", top, re.M)
if not m:
    sys.exit("dv_sink_prep: z486_mister.sv: CLOCK_RATE_HZ not found")
clock_rate = int(m.group(1).replace("_", ""))
# the output stage runs on clk_vga since z486 20261222; the fork defines it as clk_sys (the raster's clock)
m = re.search(r"^wire\s+clk_vga\s*=\s*(\w+)\s*;", top, re.M)
if not m:
    sys.exit("dv_sink_prep: z486_mister.sv: the clk_vga definition was not found")
if m.group(1) != "clk_sys":
    sys.exit(f"dv_sink_prep: z486_mister.sv: clk_vga is {m.group(1)}, the bench only has clk_sys: extend it")
core_out = (f"localparam CLOCK_RATE_HZ = {clock_rate};   // from z486_mister.sv\n"
            "wire clk_vga = clk_sys;                 // from z486_mister.sv\n") + core_out

# ---- the framework's pieces
sys_top = read("sys/sys_top.v")
sync_fix = cut(sys_top, "module sync_fix", "endmodule", "sync_fix in sys_top.v")
csync = cut(sys_top, "module csync", "endmodule", "csync in sys_top.v")
dv_decl = "wire dv_hs_osd, dv_vs_osd, dv_cs_osd;"
a = sys_top.find(dv_decl)
if a < 0:
    sys.exit("dv_sink_prep: the direct-video stage in sys_top.v: its declarations were not found")
dv_block = cut(sys_top[a:], "always @(posedge clk_vid) begin", "\nend\n", "the direct-video stage in sys_top.v")
for needed in ("dv_de1 <=", "dv_hs1 <=", "dv_data<=", "hss"):
    if needed not in dv_block:
        sys.exit(f"dv_sink_prep: the direct-video stage in sys_top.v no longer has {needed!r}: read it again")

# ---- the VGA block's ports, tasks and tables from the porch bench
porch = read("tests/tb_vga_porch.sv")
a = porch.find("module tb_vga_porch;")
b = porch.find("task automatic load_tables")
c = porch.find("endtask", b)
if a < 0 or b < 0 or c < 0:
    sys.exit("dv_sink_prep: tests/tb_vga_porch.sv: declarations or load_tables not found")
vga_part = porch[a + len("module tb_vga_porch;"):c + len("endtask")]
clock_line = "    always #5 clk_sys = ~clk_sys;\n"
if clock_line not in vga_part:
    sys.exit("dv_sink_prep: tests/tb_vga_porch.sv: the clock line was not found")
vga_part = vga_part.replace(clock_line, f"    always #{500.0 / (clock_rate / 1e6):.3f} clk_sys = ~clk_sys;           // {clock_rate / 1e6:g} MHz, the raster's clock\n")

template = io.open(os.path.join(here, "tb_dv_sink.tpl.sv"), encoding="utf-8").read().replace("\r\n", "\n")
for key, text in (("//@@CORE_OUT@@", core_out), ("//@@SYNC_FIX@@", sync_fix), ("//@@CSYNC@@", csync),
                  ("//@@DV_BLOCK@@", dv_block), ("//@@VGA_PART@@", vga_part)):
    if key not in template:
        sys.exit(f"dv_sink_prep: the template has no {key}")
    template = template.replace(key, text)
rate_line = "        clock_rate_vga = 28'd85_000_000;\n"
if rate_line not in template:
    sys.exit("dv_sink_prep: the template's clock_rate_vga line was not found")
template = template.replace(rate_line, f"        clock_rate_vga = 28'd{clock_rate};\n")

os.makedirs(out_dir, exist_ok=True)
dst = os.path.join(out_dir, "tb_dv_sink.sv")
io.open(dst, "w", encoding="utf-8", newline="\n").write(template)
print(f"{dst}: output stage {core_out.count(chr(10)) + 1} lines, direct-video stage {dv_block.count(chr(10)) + 1} lines")
