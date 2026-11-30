#!/usr/bin/env python3
"""Rewrite KiCad's placement (CPL) file with the column names JLCPCB wants.

Usage: scripts/jlc_cpl.py <board>-all-pos.csv <board>-jlc-cpl.csv
PCBWay takes the same file.
"""
import csv
import sys


def main(src, dst):
    with open(src, encoding="utf-8") as f, open(dst, "w", newline="", encoding="utf-8") as o:
        w = csv.writer(o)
        w.writerow(["Designator", "Mid X", "Mid Y", "Layer", "Rotation"])
        for r in csv.DictReader(f):
            side = "Top" if r["Side"] == "top" else "Bottom"
            w.writerow([r["Ref"], f'{r["PosX"]}mm', f'{r["PosY"]}mm', side, r["Rot"]])


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__.strip())
    main(*sys.argv[1:])
