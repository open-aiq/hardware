# Every board lives in pcb/<board>/. BOARD picks one; checks and verify run
# on all of them when it's unset.
BOARDS  := $(patsubst %/,%,$(sort $(dir $(wildcard pcb/*/*.kicad_pro))))
BOARD   ?=
TARGETS := $(if $(BOARD),pcb/$(BOARD),$(BOARDS))

.PHONY: help export release checks lint\:check verify ci ci\:lint ci\:checks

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

## ci: Run every CI step, as PRs into main and make release do: ci:lint, ci:checks
ci:
	@$(MAKE) --no-print-directory ci:lint
	@$(MAKE) --no-print-directory ci:checks

## ci:lint: CI step: check the scripts' syntax
ci\:lint:
	@$(MAKE) --no-print-directory lint:check

## ci:checks: CI step: run ERC and DRC on every board
ci\:checks: checks

include scripts/cd.mk
