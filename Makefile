# Every board lives in pcb/<board>/. BOARD picks one; checks and verify run
# on all of them when it's unset.
BOARDS  := $(patsubst %/,%,$(sort $(dir $(wildcard pcb/*/*.kicad_pro))))
BOARD   ?=
VERSION ?=
TARGETS := $(if $(BOARD),pcb/$(BOARD),$(BOARDS))

.PHONY: help export release checks lint\:check verify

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

## release: Gather a board's release downloads into dist/ — make release BOARD=proto2 VERSION=v0.4.9
release:
	@test -n "$(BOARD)" -a -n "$(VERSION)" || { echo "usage: make release BOARD=<board> VERSION=<version>"; exit 1; }
	scripts/release.sh pcb/$(BOARD) $(VERSION)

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
