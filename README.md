# Open AIQ hardware

PCB designs (KiCad) for the Open AIQ air-quality monitor.
Firmware lives in [open-aiq/device](https://github.com/open-aiq/device); its
[`src/board.rs`](https://github.com/open-aiq/device/blob/main/src/board.rs) is the source of truth for the GPIO map.

## Layout

| Path | Contents |
| --- | --- |
| `pcb/proto2/` | Prototype 2: carrier PCB for the ESP32-S3 devkit with sensor connectors |
| `lib/` | My own symbols and footprints, shared by every board |
| `scripts/` | `export.sh`, which builds a board's outputs from the command line, and `release.sh`, which gathers a release's downloads |

Each PCB folder holds the KiCad project, one printable PDF (schematic, copper,
drill map, assembly guide, BOM and renders), a design rationale PDF, and the
fabrication outputs under `fab/`: Gerbers, the BOM and placement files, and
JLCPCB and PCBWay BOMs. Its README covers the parts, the pin map and what to
check before you build.

Still to come: an SMT board with the ESP32-S3 module on it, a battery-powered
revision, and a 3D-printed enclosure.

## Working in KiCad

Everything here is a normal KiCad 10 project, and the KiCad files are the source
of truth. Open `pcb/<board>/<board>.kicad_pro` and edit the schematic and board
as you would any other design.

- **Libraries need no setup.** My own symbols and footprints live in
  [`lib/`](lib), and each project finds them through `${KIPRJMOD}`. A part I've
  adapted, like the lying-down capacitor footprints, is saved there under its
  own name, so *Update footprints from library* keeps my changes.
- **Rules live in the project.** Net classes (wider power tracks), clearances and
  via sizes are set in *Board Setup*, so DRC is ready to go. The board opens
  with zero ERC and DRC messages. If you see one, it's new.
- **Outputs come from a jobset.** Open `<board>.kicad_jobset` from the project
  window (or *File → Jobsets*) and run it. It checks ERC and DRC, then writes the
  schematic PDF, the copper PDFs, Gerbers, drill files, the BOM and the
  placement file.
- **The command line runs the same jobset.** From the repo root,
  `scripts/export.sh pcb/<board>` runs it with `kicad-cli`, then adds what KiCad
  doesn't make on its own: a zipped Gerber set, a JLCPCB-format placement file,
  JLCPCB and PCBWay BOMs, 3D renders and a printable PDF. That PDF has the
  schematic, the copper, a drill map, the board's hand assembly guide (if it
  has one), the BOM and placement tables, and the three renders. Merging it needs
  `qpdf` or Python's `pypdf`, and the script checks for one before it starts.

Please commit your KiCad edits and the regenerated outputs together, so the PDFs
and fab files always match the design.

## Releases

A release carries only what you need to order and build a board: the zipped
Gerbers and the printable PDF, plus `SHA256SUMS`. The BOM and placement files
stay in the repo under `fab/`.

`scripts/release.sh pcb/<board> <version>` runs the export, then copies those
files into `dist/<version>/` with the version in their names and prints the
`gh release upload` command. Set `SKIP_EXPORT=1` to reuse the outputs you
already have.

## Roadmap

Planned work is tracked on the [Open AIQ Roadmap](https://github.com/orgs/open-aiq/projects/1) board.
