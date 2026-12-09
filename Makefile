# The automation entry point. CI calls `make check`; so does a contributor.
#
# Nothing here installs anything. The toolchain arrives from `guix shell -D -f guix.scm`.

SHELL := /bin/bash

.PHONY: check docs contract compile invariants site clean

# The documents themselves: they hold together, and they say what the
# architecture says about this repository. Nothing here needs an implementation.
docs: pairing contracts

# The contracts as executable assertions, against the implementation. This is a
# different question from whether the documents are sound, and it cannot be
# answered until there is something to run it against.
contract: invariants

check: docs compile contract

# Every source file compiles, and the compiler's warnings are the check. A
# hand-run load reports only that something failed; `guild compile' names the
# file, line and column, and -W3 catches an unbound name, a wrong argument
# count and a macro used before it is defined.
compile:
	@fail=0; \
	for f in $$(find src -name '*.scm' | sort); do \
	  err=$$(guild compile -W3 -o /tmp/compile-check.go "$$f" 2>&1 \
	        | grep -E '^[^ ]+:[0-9]+:[0-9]+: (warning|error):' | grep -v 'unknown warning'); \
	  if [ -n "$$err" ]; then echo "$$err"; fail=1; fi; \
	done; \
	if [ $$fail -ne 0 ]; then echo "compile: warnings found"; exit 1; fi

# Every bilingual pair was edited together.
pairing:
	python3 scripts/verify-pairing.py

# Every component this repository ships has a contract document.
contracts:
	python3 scripts/verify-contracts.py

# The contracts in docs/reference/, as executable assertions. The suite is written
# against the documents, so it runs before there is anything to run it against: with
# no implementation it fails loudly rather than passing by having nothing to check.
invariants:
	@if [ ! -f src/eutopia/compaction.scm ]; then \
	  echo "no implementation at src/eutopia/compaction.scm"; \
	  echo "the contract suite cannot run"; \
	  exit 1; \
	fi
	guile -L src -L test test/invariants.scm

site:
	mkdocs build --clean --strict

clean:
	rm -rf site
