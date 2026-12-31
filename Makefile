# Every board lives in pcb/<board>/. BOARD picks one; checks and verify run
# on all of them when it's unset.
BOARDS  := $(patsubst %/,%,$(sort $(dir $(wildcard pcb/*/*.kicad_pro))))
BOARD   ?=
TARGETS := $(if $(BOARD),pcb/$(BOARD),$(BOARDS))

# KiCad version for local checks and CI. CI's container image
# (.github/workflows/checks.yml) must match; ci:kicad fails there if not.
KICAD_VERSION := 10.0.8
# On a Mac, .envrc (direnv) puts KiCad.app's kicad-cli on PATH.
KICAD_CLI     ?= kicad-cli
# The README check's own Python tools (git-ignored). The stamp names the
# Python version, so a Python upgrade rebuilds the venv.
VENV          := .venv
PYTHON_VERSION := $(shell python3 -c 'import platform; print(platform.python_version())' 2>/dev/null)
VENV_STAMP    := $(VENV)/.installed-$(PYTHON_VERSION)

.PHONY: help init export release kicad\:check checks lint\:check readme\:check verify ci ci\:kicad ci\:lint ci\:checks ci\:readme ci\:workflows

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
	@have="$$($(KICAD_CLI) version 2>/dev/null)"; \
	if [ "$$have" = "$(KICAD_VERSION)" ]; then echo "KiCad $$have, as pinned."; exit 0; fi; \
	if [ -z "$$have" ]; then \
		echo "error: KiCad $(KICAD_VERSION) is needed, but kicad-cli wasn't found."; \
	else \
		echo "error: KiCad $(KICAD_VERSION) is needed, but $(KICAD_CLI) is $$have."; \
	fi; \
	echo "Install it, then run make init again:"; \
	echo "  Download $(KICAD_VERSION): https://www.kicad.org/download/"; \
	echo "  Homebrew:            brew install --cask kicad   (installs the newest; check it's $(KICAD_VERSION))"; \
	echo "On a Mac, run direnv allow here once: .envrc puts KiCad.app's kicad-cli on PATH."; \
	echo "Installed somewhere else? Set KICAD_CLI to its kicad-cli."; \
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

## readme:check: Check every README is the docs link stub (rule: scripts/readme_stub.py)
readme\:check: $(VENV_STAMP)
	@$(VENV)/bin/python scripts/test_readme_stub.py
	@$(VENV)/bin/python scripts/readme_check.py
	@echo "READMEs OK"

# pymarkdownlnt and its dependencies, each file hash checked against
# scripts/requirements.txt.
$(VENV_STAMP): scripts/requirements.txt
	@rm -rf $(VENV)
	@python3 -m venv $(VENV)
	@$(VENV)/bin/pip install --quiet --disable-pip-version-check \
		--require-hashes -r scripts/requirements.txt
	@touch $@

## verify: Run lint:check, readme:check, then checks
# Recipes, not prerequisites: make 3.81 (macOS) doesn't unescape \: there.
verify:
	@$(MAKE) --no-print-directory lint:check
	@$(MAKE) --no-print-directory readme:check
	@$(MAKE) --no-print-directory checks

## ci: Run every CI step, as PRs into main and make release do: ci:kicad, ci:lint, ci:readme, ci:workflows, ci:checks
ci:
	@$(MAKE) --no-print-directory ci:kicad
	@$(MAKE) --no-print-directory ci:lint
	@$(MAKE) --no-print-directory ci:readme
	@$(MAKE) --no-print-directory ci:workflows
	@$(MAKE) --no-print-directory ci:checks

## ci:kicad: CI step: check kicad-cli is the pinned KiCad version
ci\:kicad:
	@$(MAKE) --no-print-directory kicad:check

## ci:lint: CI step: check the scripts' syntax
ci\:lint:
	@$(MAKE) --no-print-directory lint:check

## ci:checks: CI step: run ERC and DRC on every board
ci\:checks: checks

## ci:workflows: CI step: check workflows build their JSON with jq
ci\:workflows:
	@bash scripts/check-workflow-json.sh

## ci:readme: CI step: check every README is the docs link stub
ci\:readme:
	@$(MAKE) --no-print-directory readme:check

include scripts/cd.mk
