#!/usr/bin/env bash
# Gather a board's release downloads. A release carries only what you need to
# order and build the board: the zipped Gerbers and the one printable PDF, plus
# SHA256SUMS. Everything else (BOM and CPL files, renders, notes) stays in the
# repo.
#
# Usage: scripts/release.sh pcb/<board> <version>
#   e.g. scripts/release.sh pcb/proto2 v0.4.9
# The board folder, lib/ and scripts/ must have no uncommitted changes, so the
# downloads match the repo. It runs scripts/export.sh first; set SKIP_EXPORT=1
# to use the outputs already committed in the board folder. The files land in
# dist/<board>-<version>/, named with the board's revision from its
# .kicad_pcb, and the script prints the gh command that uploads them. Tags are
# repo-wide (v0.4.9), as in earlier releases. It doesn't create or change a
# release.
set -euo pipefail

usage="usage: scripts/release.sh pcb/<board> <version>"
dir="${1:?$usage}"
version="${2:?$usage}"
dir="${dir%/}"
name="$(basename "$dir")"
root="$(cd "$(dirname "$0")/.." && pwd)"
repo=open-aiq/hardware
cd "$root"

if [ ! -f "$dir/$name.kicad_pcb" ]; then
  echo "error: $dir/$name.kicad_pcb not found" >&2
  exit 1
fi
if [ -n "$(git status --porcelain -- "$dir" lib scripts)" ]; then
  echo "error: $dir, lib/ or scripts/ has uncommitted changes; commit them first:" >&2
  git status --short -- "$dir" lib scripts >&2
  exit 1
fi

if [ "${SKIP_EXPORT:-0}" != 1 ]; then
  scripts/export.sh "$dir"
  # Every export rewrites dates inside the Gerbers and PDFs, so changes here
  # are expected. If the content changed too, commit the outputs.
  if [ -n "$(git status --porcelain -- "$dir")" ]; then
    echo "note: the export changed these files. If more than dates changed, commit them before you publish:"
    git status --short -- "$dir" | sed 's/^/  /'
    echo
  fi
fi

rev="$(sed -n 's/.*(rev "\(.*\)").*/\1/p' "$dir/$name.kicad_pcb" | head -1)"
stem="$name${rev:+-rev$rev}-$version"
out="dist/$name-$version"
rm -rf "$out"
mkdir -p "$out"

copy() {
  if [ ! -f "$1" ]; then
    echo "error: $1 is missing; run scripts/export.sh $dir" >&2
    exit 1
  fi
  cp "$1" "$out/$2"
}
copy "$dir/fab/$name-gerbers.zip" "$stem-gerbers.zip"
copy "$dir/$name.pdf" "$stem.pdf"

(cd "$out" && shasum -a 256 -- * > SHA256SUMS)

echo "Release files for $name $version in $out:"
ls -1 "$out" | sed 's/^/  /'
echo
if command -v gh >/dev/null 2>&1 && gh release view "$version" -R "$repo" >/dev/null 2>&1; then
  echo "Upload them to the $version release with:"
  echo "  gh release upload $version $out/* -R $repo"
else
  echo "There's no $version release on $repo yet (or gh couldn't check)."
  echo "Create it with the files attached:"
  echo "  gh release create $version $out/* -R $repo --title \"$version\" --notes \"...\""
fi
