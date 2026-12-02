# Open AIQ hardware

PCB designs (KiCad) for the Open AIQ air-quality monitor.
Firmware lives in [open-aiq/device](https://github.com/open-aiq/device); its
[`src/board.rs`](https://github.com/open-aiq/device/blob/main/src/board.rs) is the source of truth for the GPIO map.

## Layout

| Path | Contents |
| --- | --- |
| `pcb/proto2/` | Prototype 2: carrier PCB for the ESP32-S3 devkit with sensor connectors |
| `lib/` | My own symbols and footprints, shared by every board |
| `scripts/` | `export.sh`, which builds a board's outputs from the command line, `checks.sh`, which runs ERC and DRC, and `release.sh`, which gathers a release's downloads |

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

- **Run `make init` once.** It checks you have KiCad 10.0.8 (the version CI
  uses) and Python, and tells you how to install them if not. On a Mac,
  run `direnv allow` once first: [`.envrc`](.envrc) puts the `kicad-cli`
  inside KiCad.app on your PATH whenever you're in this folder.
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
  `make export BOARD=<board>` (or `scripts/export.sh pcb/<board>`) runs it with
  `kicad-cli`, then adds what KiCad doesn't make on its own: a zipped Gerber
  set, a JLCPCB-format placement file, JLCPCB and PCBWay BOMs, 3D renders,
  schematic and copper SVGs for the docs site, the
  design rationale PDF and a printable PDF. That PDF has the schematic, the
  copper, a drill map, the board's hand assembly guide (if it has one), the BOM
  and placement tables, and the three renders. It needs `typst`, `zip`,
  `python3`, and `qpdf` or Python's `pypdf`, and it checks for them before it
  starts. If ERC or DRC finds anything, even a warning, it stops and points you
  to the reports in `checks/`. A failed run puts the previous outputs back, so
  you never end up with half a set.
- **`make checks` runs ERC and DRC on their own**, on every board, and CI runs
  it on each push and pull request. `make help` lists the rest.

Please commit your KiCad edits and the regenerated outputs together, so the PDFs
and fab files always match the design.

## Releases

`main` only takes PRs, and nothing on it ships by itself. A release is a
branch: `make release` cuts `release/vX.Y.Z`, and merging its PR into `deploy`
ships it.

```sh
make release version=patch info="Proto2 rev J"
make release version=0.4.7 info="Proto2 rev J" commit=abc1234   # an older commit on main
```

Everything is built on your Mac:

1. **Checks.** You're on `main`, the commit is on `origin/main` and holds
   everything already on `deploy`, the version is new and higher, and its
   major.minor is in the docs
   [version registry](https://docs.air-iq.net/versions.json). A new major or
   minor has to be registered there first. `info` is the 1-3 word label on the
   releases page.
2. **A release branch.** A temporary worktree at that commit, on
   `release/vX.Y.Z`, with `deploy` merged in so the PR merges cleanly. Your
   checkout and its uncommitted work aren't touched.
3. **Build.** Each board's committed Gerber zip, PDF, schematic and copper SVGs and 3D renders are copied out (the docs site's hardware page shows the images), named with its revision and the version (like `proto2-revI-v0.4.9.pdf`). Run `make export BOARD=<board>` and merge the outputs to `main` first. Nothing is version-stamped, so the release commit is empty.
4. **Tag and draft.** One commit, `Release vX.Y.Z: <info>`, and an annotated
   tag. Branch and tag are pushed together, and a draft GitHub release gets
   the files plus `SHA256SUMS`.

Actions then opens the PR into `deploy`, and its `release-guard` check makes
sure it's a clean release. Merge it with **Create a merge commit**: that
publishes the release, which is the delivery for the boards, and tells the docs site, which lists the release
with its label. To drop a release, close the PR instead; the tag stays, so the
next release takes a higher version.

Every stage runs through make, so Actions and your Mac run the same
thing. `make ci` is what every PR into `main` has to pass
(`make ci:<step>` runs one step), and `make release` runs it too. After
the tag, Actions runs the `make cd:*` targets from
[`scripts/cd.mk`](scripts/cd.mk); `make help` lists them.

Once a release ships, Actions merges `deploy` back into `main`
(`make cd:backmerge`), so `main` has the release commit and the next
release merges cleanly. Its message carries `[skip ci]`, so CI doesn't run
again on code it already checked.

`DRY_RUN=1 make release ...` runs every step up to the tag, then throws it
away. [`scripts/release.sh`](scripts/release.sh) is the same in every Open AIQ
repository; this one's settings and build steps are in
[`scripts/release.config.sh`](scripts/release.config.sh). It needs an
authenticated [`gh`](https://cli.github.com) CLI.

## Roadmap

Planned work is tracked on the [Open AIQ Roadmap](https://github.com/orgs/open-aiq/projects/1) board.
