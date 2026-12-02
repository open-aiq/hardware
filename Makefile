# Every board lives in pcb/<board>/. BOARD picks one; checks and verify run
# on all of them when it's unset.
BOARDS  := $(patsubst %/,%,$(sort $(dir $(wildcard pcb/*/*.kicad_pro))))
BOARD   ?=
TARGETS := $(if $(BOARD),pcb/$(BOARD),$(BOARDS))

# KiCad version for local checks and CI. CI's container image
# (.github/workflows/checks.yml) must match; ci:kicad fails there if not.
KICAD_VERSION := 10.0.8
# kicad-cli on PATH, else the one inside KiCad.app on macOS. Exported, so
# scripts/checks.sh and scripts/export.sh use the same one.
KICAD_CLI     ?= $(firstword $(shell command -v kicad-cli 2>/dev/null) \
                   $(wildcard /Applications/KiCad/KiCad.app/Contents/MacOS/kicad-cli))
export KICAD_CLI

.PHONY: help init export release kicad\:check checks lint\:check verify ci ci\:kicad ci\:lint ci\:checks

## help: Show available commands
help:
	@echo "Available commands:"
	@echo ""
	@sed -n 's/^## //p' $(MAKEFILE_LIST) | awk '{ i = index($$0, ": "); if (i) printf "  %-16s %s\n", substr($$0, 1, i - 1), substr($$0, i + 2); else print "" }'
	@echo ""
	@echo "Boards: $(notdir $(BOARDS))"

## export: Regenerate a board's PDFs, fab files and renders — make export BOARD=proto2
export:
	@test -n "$(BOARD)" || { echo "usage: make export BOARD=<board>"; exit 1; }
	scripts/export.sh pcb/$(BOARD)

## release: Cut release/vX.Y.Z, tag and draft the GitHub release; its PR into deploy ships it — make release version=<major|minor|patch|x.y.z> info="<1-3 words>" [commit=<sha>]
release:
	@RELEASE_VERSION="$(version)" RELEASE_INFO="$(info)" RELEASE_COMMIT="$(commit)" \
		bash scripts/release.sh

## init: Check KiCad and Python, the two things the checks and exports need
init:
	@$(MAKE) --no-print-directory kicad:check
	@command -v python3 >/dev/null 2>&1 || { \
		echo "error: python3 isn't installed. The export scripts need it."; \
		echo "  mise (recommended): mise use -g python"; \
		echo "  Homebrew:           brew install python"; \
		exit 1; }
	@echo "Python $$(python3 -c 'import platform; print(platform.python_version())'), ready."
	@echo "Ready. Run make help to see what's next."

## kicad:check: Check kicad-cli is the pinned KiCad version
kicad\:check:
	@have="$$( [ -n "$(KICAD_CLI)" ] && "$(KICAD_CLI)" version 2>/dev/null)"; \
	if [ "$$have" = "$(KICAD_VERSION)" ]; then echo "KiCad $$have, as pinned."; exit 0; fi; \
	if [ -z "$$have" ]; then \
		echo "error: KiCad $(KICAD_VERSION) is needed, but kicad-cli wasn't found."; \
	else \
		echo "error: KiCad $(KICAD_VERSION) is needed, but $(KICAD_CLI) is $$have."; \
	fi; \
	echo "Install it, then run make init again:"; \
	echo "  Download $(KICAD_VERSION): https://www.kicad.org/download/"; \
	echo "  Homebrew:            brew install --cask kicad   (installs the newest; check it's $(KICAD_VERSION))"; \
	echo "If it's installed somewhere unusual, set KICAD_CLI to its kicad-cli."; \
	echo "To move to a new KiCad, change KICAD_VERSION here and the image in .github/workflows/checks.yml."; \
	exit 1

## checks: Run ERC and DRC (warnings count too) on every board, or on BOARD
checks:
	@for b in $(TARGETS); do scripts/checks.sh $$b || exit 1; done

## lint:check: Check the scripts' syntax
lint\:check:
	@for f in scripts/*.sh; do bash -n $$f || exit 1; done
	@python3 -m py_compile scripts/*.py && rm -rf scripts/__pycache__
	@echo "Scripts OK"

## verify: Run lint:check, then checks
verify: lint\:check checks

## ci: Run every CI step, as PRs into main and make release do: ci:kicad, ci:lint, ci:checks
ci:
	@$(MAKE) --no-print-directory ci:kicad
	@$(MAKE) --no-print-directory ci:lint
	@$(MAKE) --no-print-directory ci:checks

## ci:kicad: CI step: check kicad-cli is the pinned KiCad version
ci\:kicad:
	@$(MAKE) --no-print-directory kicad:check

## ci:lint: CI step: check the scripts' syntax
ci\:lint:
	@$(MAKE) --no-print-directory lint:check

## ci:checks: CI step: run ERC and DRC on every board
ci\:checks: checks

include scripts/cd.mk
