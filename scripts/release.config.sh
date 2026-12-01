# shellcheck shell=bash
# Hardware settings for scripts/release.sh (sourced, not run).
#
# A release carries only what you need to order and build each board: the
# zipped Gerbers and the one printable PDF, named with the board's revision
# from its .kicad_pcb, plus SHA256SUMS. It also carries the schematic and
# copper SVGs and the three 3D renders, which the docs site's hardware page
# shows. They're the outputs committed in each
# board folder, so run `make export BOARD=<board>` and merge the result to
# main before you release. Nothing is version-stamped, so the release commit
# is empty.

COMPONENT=hardware
VERSION_FILES=""

build_artifacts() {
	local next="$1" out="$2" dir name rev stem file
	for dir in pcb/*/; do
		dir="${dir%/}"
		name="$(basename "$dir")"
		[ -f "$dir/$name.kicad_pcb" ] || continue
		rev="$(sed -n 's/.*(rev "\(.*\)").*/\1/p' "$dir/$name.kicad_pcb" | head -1)"
		stem="$name${rev:+-rev$rev}-$next"
		for file in "$dir/fab/$name-gerbers.zip" "$dir/$name.pdf" \
			"$dir/renders/$name"-{schematic.svg,copper.svg,iso.png,top.png,bottom.png}; do
			[ -f "$file" ] || die "$file is missing; run make export BOARD=$name and merge it to main"
		done
		cp "$dir/fab/$name-gerbers.zip" "$out/$stem-gerbers.zip"
		cp "$dir/$name.pdf" "$out/$stem.pdf"
		# The docs site's Schematic and PCB views read these from the release.
		for view in schematic.svg copper.svg iso.png top.png bottom.png; do
			cp "$dir/renders/$name-$view" "$out/$stem-$view"
		done
		echo "    $name${rev:+ rev $rev}"
	done
}

# make cd:deploy. Nothing to deploy: the published GitHub release with each
# board's Gerbers and PDF is the delivery.
deploy_release() {
	echo "The $1 board files are on its GitHub release."
}
