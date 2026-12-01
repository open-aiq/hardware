#!/usr/bin/env bash
# Run ERC and DRC on a board on their own, counting warnings as well as
# errors, and keep the reports in <board>/checks/. CI runs this on every push.
#
# Usage: scripts/checks.sh pcb/<board>
# Needs kicad-cli (KiCad 10); set KICAD_CLI if it isn't on your PATH.
set -euo pipefail

dir="${1:?usage: scripts/checks.sh pcb/<board>}"
dir="${dir%/}"
name="$(basename "$dir")"
cli="${KICAD_CLI:-kicad-cli}"

# On macOS, give KiCad's bundled fontconfig a config it can read, so
# kicad-cli doesn't flood the output with Homebrew's fontconfig warnings
# (see scripts/fonts.conf). A FONTCONFIG_FILE you set yourself wins.
if [ "$(uname -s)" = Darwin ]; then
  root="$(cd "$(dirname "$0")/.." && pwd)"
  export FONTCONFIG_FILE="${FONTCONFIG_FILE:-$root/scripts/fonts.conf}"
fi

if ! command -v "$cli" >/dev/null 2>&1; then
  echo "error: $cli not found; install KiCad 10, or set KICAD_CLI to its kicad-cli" >&2
  exit 1
fi
if [ ! -f "$dir/$name.kicad_pro" ]; then
  echo "error: $dir/$name.kicad_pro not found" >&2
  exit 1
fi

cd "$dir"
mkdir -p checks
failed=0
"$cli" sch erc --severity-all --exit-code-violations \
  -o "checks/$name-erc.rpt" "$name.kicad_sch" || failed=1
"$cli" pcb drc --schematic-parity --refill-zones --severity-all --exit-code-violations \
  -o "checks/$name-drc.rpt" "$name.kicad_pcb" || failed=1
if [ "$failed" = 1 ]; then
  echo "error: ERC or DRC found a problem in $name; see the reports in $dir/checks/" >&2
  exit 1
fi
echo "$name: ERC and DRC clean"
