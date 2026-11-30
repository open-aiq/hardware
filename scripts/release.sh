#!/usr/bin/env bash
# Gather a board's release downloads. A release carries only what you need to
# order and build the board: the zipped Gerbers and the one printable PDF, plus
# SHA256SUMS. Everything else (BOM and CPL files, renders, notes) stays in the
# repo.
#
# Usage: scripts/release.sh pcb/<board> <version>
#   e.g. scripts/release.sh pcb/proto2 v0.4.9
# It runs scripts/export.sh first; set SKIP_EXPORT=1 to use the outputs already
# in the board folder. The files land in dist/<version>/, and the script prints
# the gh command that uploads them. It doesn't create or change a release.
set -euo pipefail

dir="${1:?usage: scripts/release.sh pcb/<board> <version>}"
version="${2:?usage: scripts/release.sh pcb/<board> <version>}"
dir="${dir%/}"
name="$(basename "$dir")"
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if [ "${SKIP_EXPORT:-0}" != 1 ]; then
  scripts/export.sh "$dir"
fi

out="dist/$version"
rm -rf "$out"
mkdir -p "$out"

copy() {
  if [ ! -f "$1" ]; then
    echo "error: $1 is missing; run scripts/export.sh $dir" >&2
    exit 1
  fi
  cp "$1" "$out/$2"
}

# One zip and one PDF per variant, or one of each without variants
variants=()
for g in "$dir"/fab/*/gerbers; do
  [ -d "$g" ] && variants+=("$(basename "$(dirname "$g")")")
done
if [ "${#variants[@]}" -gt 0 ]; then
  for v in "${variants[@]}"; do
    copy "$dir/fab/$v/$name-$v-gerbers.zip" "$name-$v-$version-gerbers.zip"
    copy "$dir/$name-$v.pdf" "$name-$v-$version.pdf"
  done
else
  copy "$dir/fab/$name-gerbers.zip" "$name-$version-gerbers.zip"
  copy "$dir/$name.pdf" "$name-$version.pdf"
fi

(cd "$out" && shasum -a 256 -- * > SHA256SUMS)

echo "Release files for $name $version in $out:"
ls -1 "$out" | sed 's/^/  /'
echo
echo "Upload them with:"
echo "  gh release upload $version $out/* -R open-aiq/hardware"
