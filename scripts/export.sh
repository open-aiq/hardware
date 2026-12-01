#!/usr/bin/env bash
# Regenerate a board's outputs from the command line. It runs the same KiCad jobset
# (<board>.kicad_jobset) that you can run from KiCad's GUI, then adds what KiCad
# can't make on its own: a zipped Gerber set, a JLCPCB-format placement file,
# JLCPCB and PCBWay BOMs, 3D renders, schematic and copper SVGs (for the docs
# site), one printable PDF and the design rationale.
#
# The jobset checks ERC and DRC first, writing its reports to <board>/checks/,
# and this script stops if either finds anything, warnings included.
#
# The printable PDF (<board>.pdf) has, in order: the schematic, the copper prints
# (1:1, top then bottom, whichever the jobset makes), a drill map, the board's
# hand assembly guide (<board>-guide.typ, if there is one), the BOM and placement
# (CPL) tables, and the three 3D renders (iso, top, bottom), each on its own A4
# page. <board>-rationale.typ, if there is one, becomes <board>-rationale.pdf.
#
# The previous outputs are set aside while it runs and put back if anything
# fails, so a failed run leaves the last good set in place.
#
# Usage: scripts/export.sh pcb/<board>
# Needs kicad-cli (KiCad 10), typst, zip, python3, and qpdf or pypdf; set
# KICAD_CLI if kicad-cli isn't on your PATH.
# RENDER_ZOOM sets the render camera zoom (default 0.95).
set -euo pipefail

dir="${1:?usage: scripts/export.sh pcb/<board>}"
dir="${dir%/}"
name="$(basename "$dir")"
cli="${KICAD_CLI:-kicad-cli}"
root="$(cd "$(dirname "$0")/.." && pwd)"

# On macOS, give KiCad's bundled fontconfig a config it can read, so
# kicad-cli doesn't flood the output with Homebrew's fontconfig warnings
# (see scripts/fonts.conf). A FONTCONFIG_FILE you set yourself wins.
if [ "$(uname -s)" = Darwin ]; then
  export FONTCONFIG_FILE="${FONTCONFIG_FILE:-$root/scripts/fonts.conf}"
fi

if [ ! -f "$dir/$name.kicad_pro" ]; then
  echo "error: $dir/$name.kicad_pro not found" >&2
  exit 1
fi

# Check every tool before touching anything
need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "error: $1 not found${2:+; $2}" >&2
    exit 1
  fi
}
need "$cli" "install KiCad 10, or set KICAD_CLI to its kicad-cli"
need typst "see https://typst.app"
need zip
need python3
if command -v qpdf >/dev/null 2>&1; then
  merger=qpdf
elif python3 -c "import pypdf" 2>/dev/null; then
  merger=pypdf
else
  echo "error: merging the PDF needs qpdf (brew install qpdf) or pypdf (pip install pypdf)" >&2
  exit 1
fi

cd "$dir"
here="$(pwd)"
rel="${here#"$root"/}"
title="$(sed -n 's/.*(title "\(.*\)").*/\1/p' "$name.kicad_pcb" | head -1)"
rev="$(sed -n 's/.*(rev "\(.*\)").*/\1/p' "$name.kicad_pcb" | head -1)"

# The jobset writes the schematic and copper prints next to the project; they
# only feed the merged PDF. The rest of the intermediate pages go in $work.
plots=("$name-top.pdf" "$name-bottom.pdf")
outputs=(fab renders "$name.pdf")
[ -f "$name-rationale.typ" ] && outputs+=("$name-rationale.pdf")
stash="$(mktemp -d)"
work="$(mktemp -d)"
ok=0
finish() {
  rm -f "${plots[@]}"
  rm -rf "$work"
  if [ "$ok" != 1 ]; then
    local o
    for o in "${outputs[@]}"; do
      rm -rf "$o"
      if [ -e "$stash/$o" ]; then mv "$stash/$o" "$o"; fi
    done
    echo "error: export failed, so the previous outputs are back in place" >&2
  fi
  rm -rf "$stash"
}
trap finish EXIT

rm -f "${plots[@]}"
for o in "${outputs[@]}"; do
  if [ -e "$o" ]; then mv "$o" "$stash/"; fi
done

# ERC and DRC run inside the jobset. fail_on_error stops it on errors; the
# reports also list warnings, which should be zero too.
rm -rf checks
if ! "$cli" jobset run --stop-on-error -f "$name.kicad_jobset" "$name.kicad_pro"; then
  echo "error: the jobset failed; if ERC or DRC found a problem, the reports are in $rel/checks/" >&2
  exit 1
fi
if grep -Eqs 'ERC messages: [1-9]|Found [1-9]' checks/*.rpt; then
  echo "error: ERC or DRC found a problem; see the reports in $rel/checks/" >&2
  exit 1
fi

# Same file order and fixed timestamps on every run, so the zip only changes
# when a Gerber does
(
  cd fab/gerbers
  TZ=UTC touch -t 202001010000 ./*
  LC_ALL=C TZ=UTC zip -q -X "../$name-gerbers.zip" ./*
)

# KiCad names the single placement file <board>-all-pos.csv, whatever the
# jobset's output_filename says
pos="fab/$name-all-pos.csv"
if [ -f "$pos" ]; then
  python3 "$root/scripts/jlc_cpl.py" "$pos" "fab/$name-jlc-cpl.csv"
fi
if [ -f "fab/$name-bom.csv" ]; then
  python3 "$root/scripts/fab_bom.py" "fab/$name-bom.csv" "$name.kicad_pcb" \
    "fab/$name-jlc-bom.csv" "fab/$name-pcbway-bom.csv"
fi

mkdir -p renders
zoom="${RENDER_ZOOM:-0.95}"
render() { "$cli" pcb render --quality high --floor --background opaque -w 1800 -h 1200 "$@" "$name.kicad_pcb" >/dev/null; }
render --perspective --rotate '-40,0,25' --zoom "$zoom" -o "renders/$name-iso.png"
render --zoom "$zoom" -o "renders/$name-top.png"
render --side bottom --zoom "$zoom" -o "renders/$name-bottom.png"

# Flat diagrams for the docs site: the schematic (one SVG per sheet, merged
# into one only when there's a single sheet) and the copper with silkscreen
# and outline, cropped to the board.
"$cli" sch export svg --exclude-drawing-sheet -o "$work/sch" "$name.kicad_sch" >/dev/null
sheets=("$work"/sch/*.svg)
if [ "${#sheets[@]}" -ne 1 ]; then
  echo "error: the schematic has ${#sheets[@]} sheets; the docs expect one" >&2
  exit 1
fi
mv "${sheets[0]}" "renders/$name-schematic.svg"
"$cli" pcb export svg --mode-single --layers "B.Cu,F.Silkscreen,Edge.Cuts" \
  --page-size-mode 2 --exclude-drawing-sheet \
  -o "renders/$name-copper.svg" "$name.kicad_pcb" >/dev/null

# The 3D renders as A4 pages, laid out by typst (scripts/renders.typ)
typst compile --root "$root" --input "dir=$rel" --input "name=$name" \
  --input "title=$title" --input "rev=$rev" \
  "$root/scripts/renders.typ" "$work/renders.pdf"

# The hand assembly guide, written per board in typst (after the renders, which
# it may show)
if [ -f "$name-guide.typ" ]; then
  typst compile --root "$root" --input "title=$title" --input "rev=$rev" \
    "$name-guide.typ" "$work/guide.pdf"
fi

# The design rationale, its own PDF
if [ -f "$name-rationale.typ" ]; then
  typst compile --root "$root" --input "title=$title" --input "rev=$rev" \
    "$name-rationale.typ" "$name-rationale.pdf"
fi

# The BOM and placement files as tables (scripts/tables.typ)
bom="" cpl=""
[ -f "fab/$name-bom.csv" ] && bom="$rel/fab/$name-bom.csv"
[ -f "fab/$name-jlc-cpl.csv" ] && cpl="$rel/fab/$name-jlc-cpl.csv"
if [ -n "$bom$cpl" ]; then
  typst compile --root "$root" --input "title=$title" --input "rev=$rev" \
    --input "bom=$bom" --input "cpl=$cpl" \
    "$root/scripts/tables.typ" "$work/tables.pdf"
fi

# A drill map: every hole on the board, marked by size, with a legend. The
# jobset already makes a Gerber copy for the fab; this one is for the PDF.
"$cli" pcb export drill --format excellon --generate-map --map-format pdf \
  -o "$work/drill/" "$name.kicad_pcb" >/dev/null
mv "$work/drill/$name-drl_map.pdf" "$work/drill.pdf"

# One printable PDF: the schematic (which KiCad writes as $name.pdf), the
# copper, the drill map, the assembly guide, the BOM and CPL, then the 3D
# renders, all A4. Pages that weren't made are skipped.
parts=()
for f in "$name.pdf" "${plots[@]}" "$work/drill.pdf" "$work/guide.pdf" "$work/tables.pdf" "$work/renders.pdf"; do
  if [ -f "$f" ]; then parts+=("$f"); fi
done
if [ "$merger" = qpdf ]; then
  qpdf --empty --pages "${parts[@]}" -- "$work/merged.pdf"
else
  python3 - "$work/merged.pdf" "${parts[@]}" <<'PY'
import sys
from pypdf import PdfWriter
w = PdfWriter()
for part in sys.argv[2:]:
    w.append(part)
w.write(sys.argv[1])
PY
fi
mv "$work/merged.pdf" "$name.pdf"

ok=1
echo "Exported $name: $name.pdf (schematic, copper, drill map, assembly guide, BOM, CPL and 3D renders), fab/, renders/${outputs[3]:+, ${outputs[3]}}"
