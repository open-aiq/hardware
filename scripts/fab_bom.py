#!/usr/bin/env python3
"""Assembly BOMs for JLCPCB (by LCSC part number) and PCBWay (by manufacturer
part number), one row per part, from the LCSC, Manufacturer and MPN symbol
fields in KiCad's BOM.

Usage: scripts/fab_bom.py <board>-bom.csv <board>.kicad_pcb <jlc-bom.csv> <pcbway-bom.csv>
It stops with an error if a part has no LCSC or MPN field.
"""
import csv
import re
import sys


def natural(ref):
    """Sort key so R2 comes before R10."""
    return (re.sub(r"\d+", "", ref), int(re.sub(r"\D+", "", ref) or 0))


def footprint_kinds(board):
    """Through-hole or SMD for each reference, from its footprint's attributes."""
    kind = {}
    with open(board, encoding="utf-8") as f:
        text = f.read()
    for fp in re.split(r"\n\t\(footprint ", text)[1:]:
        ref = re.search(r'\(property "Reference" "([^"]+)"', fp)
        attr = re.search(r"\n\t\t\(attr ([^)]*)\)", fp)
        if ref and attr:
            kind[ref.group(1)] = "SMD" if "smd" in attr.group(1) else "THT"
    return kind


def main(src, board, jlc, pcbway):
    kind = footprint_kinds(board)
    rows, missing = {}, []
    with open(src, encoding="utf-8") as f:
        for r in csv.DictReader(f):
            refs = [x.strip() for x in r["Reference"].split(",") if x.strip()]
            if not r.get("LCSC") or not r.get("MPN"):
                missing += refs
                continue
            g = rows.setdefault(
                r["LCSC"],
                {"refs": [], "part": r["Part"], "mfr": r["Manufacturer"], "mpn": r["MPN"], "fps": []},
            )
            g["refs"] += refs
            fp = r["Footprint"].split(":")[-1]
            if fp not in g["fps"]:
                g["fps"].append(fp)
    if missing:
        sys.exit(f"error: no LCSC or MPN field on {', '.join(missing)}; add them in the schematic")

    groups = sorted(rows.items(), key=lambda kv: natural(sorted(kv[1]["refs"], key=natural)[0]))
    with open(jlc, "w", newline="", encoding="utf-8") as o:
        w = csv.writer(o)
        w.writerow(["Comment", "Designator", "Footprint", "LCSC Part #"])
        for lcsc, g in groups:
            w.writerow([g["part"], ",".join(sorted(g["refs"], key=natural)), " / ".join(g["fps"]), lcsc])
    with open(pcbway, "w", newline="", encoding="utf-8") as o:
        w = csv.writer(o)
        w.writerow(["Item #", "Designator", "Qty", "Manufacturer", "Mfg Part #", "Description / Value",
                    "Package/Footprint", "Type", "Your Instructions / Notes"])
        for i, (lcsc, g) in enumerate(groups, 1):
            refs = sorted(g["refs"], key=natural)
            types = sorted({kind.get(x, "THT") for x in refs})
            w.writerow([i, ",".join(refs), len(refs), g["mfr"], g["mpn"], g["part"], " / ".join(g["fps"]),
                        "/".join(types), f"LCSC {lcsc} is an exact match"])


if __name__ == "__main__":
    if len(sys.argv) != 5:
        sys.exit(__doc__.strip())
    main(*sys.argv[1:])
