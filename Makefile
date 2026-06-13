SHELL := /bin/bash

BATS ?= bats
KCOV ?= kcov
COVERAGE_DIR ?= coverage/kcov
CATALOG_LIB := $(CURDIR)/scripts/lib/catalog.sh

.PHONY: test coverage

test:
	$(BATS) tests/*.bats

coverage:
	@command -v $(KCOV) >/dev/null 2>&1 || { echo "kcov is required for coverage; install kcov or run make test"; exit 127; }
	rm -rf "$(COVERAGE_DIR)"
	$(KCOV) --include-path="$(CATALOG_LIB)" "$(COVERAGE_DIR)" $(BATS) tests/*.bats
	@coverage_json="$$(find "$(COVERAGE_DIR)" -name index.json -print | head -n 1)"; \
	if [ -z "$$coverage_json" ]; then \
		echo "coverage summary not found under $(COVERAGE_DIR)"; \
		exit 1; \
	fi; \
	coverage_percent="$$(jq -r '.percent_covered // .covered_percent // .coverage // empty' "$$coverage_json")"; \
	if [ -z "$$coverage_percent" ] || [ "$$coverage_percent" = "null" ]; then \
		echo "coverage percent not found in $$coverage_json"; \
		exit 1; \
	fi; \
	echo "coverage_percent=$$coverage_percent"
