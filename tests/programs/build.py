#!/usr/bin/env python3
"""Assemble the DOS test programs of this folder with NASM.

  python build.py [--nasm PATH] [--out DIR]      default: "nasm" from the PATH, DIR = build (beside this file)

Every source with "org 100h" becomes NAME.COM. lines4boot.asm, whose 512 bytes are a boot sector, becomes
LINES4.IMG, a 1.44 MB floppy image. sysctl_probe.asm is upstream z486_MiSTer's and is left alone.
Nothing else is needed: no linker, no DOS. Prints one line per program and ends with exit code 1 if one fails.
"""
import argparse, pathlib, re, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
FLOPPY = 1474560


def main():
    ap = argparse.ArgumentParser(description="Assemble the DOS test programs with NASM")
    ap.add_argument("--nasm", default="nasm")
    ap.add_argument("--out", default=str(HERE / "build"))
    a = ap.parse_args()
    out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    bad = 0
    for src in sorted(HERE.glob("*.asm")):
        text = src.read_text(encoding="utf-8", errors="replace")
        if re.search(r"^\s*org\s+100h", text, re.I | re.M):
            dst = out / (src.stem.upper() + ".COM")
        elif src.name == "lines4boot.asm":
            dst = out / "LINES4.IMG"
        else:
            print("%-16s skipped (not a .COM program of this fork)" % src.name); continue
        r = subprocess.run([a.nasm, "-f", "bin", "-o", str(dst), str(src)], capture_output=True, text=True)
        if r.returncode:
            bad += 1; print("%-16s FAILED\n%s" % (src.name, r.stderr.strip())); continue
        if dst.suffix == ".IMG":
            b = dst.read_bytes()
            if len(b) != 512 or b[510:] != b"\x55\xaa":
                bad += 1; print("%-16s FAILED: not a 512-byte boot sector" % src.name); continue
            dst.write_bytes(b + bytes(FLOPPY - 512))
        print("%-16s %-14s %7d bytes" % (src.name, dst.name, dst.stat().st_size))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
