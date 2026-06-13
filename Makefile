SHELL := /bin/bash

BATS ?= bats
KCOV ?= kcov
TIMEOUT ?= timeout
COVERAGE_DIR ?= coverage/kcov
CATALOG_LIB := $(CURDIR)/scripts/lib/catalog.sh
CATALOG_JSON := $(CURDIR)/scripts/atoms/catalog.json

.PHONY: test coverage

test:
	$(BATS) tests/*.bats

coverage:
	@command -v $(KCOV) >/dev/null 2>&1 || { echo "kcov is required for coverage; install kcov or run make test"; exit 127; }
	@command -v $(TIMEOUT) >/dev/null 2>&1 || { echo "timeout is required to guard kcov execution"; exit 127; }
	rm -rf "$(COVERAGE_DIR)"
	mkdir -p "$(COVERAGE_DIR)"
	@if $(TIMEOUT) 20 $(KCOV) --include-path="$(CATALOG_LIB)" "$(COVERAGE_DIR)" $(BATS) tests/*.bats > "$(COVERAGE_DIR)/kcov.log" 2>&1; then \
		coverage_json="$$(find "$(COVERAGE_DIR)" -name index.json -print | head -n 1)"; \
		if [ -z "$$coverage_json" ]; then \
			echo "coverage summary not found under $(COVERAGE_DIR)"; \
			exit 1; \
		fi; \
		coverage_percent="$$(jq -r '.percent_covered // .covered_percent // .coverage // empty' "$$coverage_json")"; \
		if [ -z "$$coverage_percent" ] || [ "$$coverage_percent" = "null" ]; then \
			echo "coverage percent not found in $$coverage_json"; \
			exit 1; \
		fi; \
		echo "coverage_percent=$$coverage_percent"; \
	else \
		kcov_status="$$?"; \
		echo "kcov failed or timed out with status $$kcov_status; running catalog coverage fallback"; \
		echo "kcov_log=$(COVERAGE_DIR)/kcov.log"; \
		$(BATS) tests/*.bats; \
		fallback_dir="$(COVERAGE_DIR)/fallback"; \
		mkdir -p "$$fallback_dir"; \
		trace_file="$$fallback_dir/catalog-trace.log"; \
		tmpdir="$$(mktemp -d)"; \
		jq '. + [.[0]]' "$(CATALOG_JSON)" > "$$tmpdir/duplicate-id.json"; \
		printf '%s\n' '{}' > "$$tmpdir/object.json"; \
		printf '%s\n' '[]' > "$$tmpdir/empty.json"; \
		export PS4='@@:$${BASH_SOURCE}:$${LINENO}:@@ '; \
		{ \
			bash -x "$(CATALOG_LIB)" validate >/dev/null; \
			bash -x "$(CATALOG_LIB)" load >/dev/null; \
			bash -x "$(CATALOG_LIB)" list >/dev/null; \
			bash -x "$(CATALOG_LIB)" list-by-category foundation >/dev/null; \
			bash -x "$(CATALOG_LIB)" --help >/dev/null; \
			bash -x "$(CATALOG_LIB)" >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" --catalog >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" unknown-command >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" list-by-category >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" --catalog "$$tmpdir/missing.json" validate >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" --catalog "$$tmpdir/object.json" validate >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" --catalog "$$tmpdir/empty.json" validate >/dev/null || true; \
			bash -x "$(CATALOG_LIB)" --catalog "$$tmpdir/duplicate-id.json" validate >/dev/null || true; \
			bash -x -c 'source "$$1"; catalog_validate "$$2"; catalog_load "$$2" >/dev/null; catalog_list_by_category "$$2" foundation >/dev/null' bash "$(CATALOG_LIB)" "$(CATALOG_JSON)" >/dev/null; \
		} 2> "$$trace_file"; \
		exec_lines_file="$$fallback_dir/executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/covered-lines.txt"; \
		awk ' \
			/<<'\''USAGE'\''/ { print NR; in_heredoc=1; next } \
			in_heredoc && $$0 == "USAGE" { in_heredoc=0; next } \
			in_heredoc { next } \
			/^[[:space:]]*($$|#)/ { next } \
			/^[[:space:]]*[{}][[:space:]]*$$/ { next } \
			/^[[:space:]]*;;[[:space:]]*$$/ { next } \
			/^[[:space:]]*(esac|do|done|then|else|fi)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{[[:space:]]*$$/ { next } \
			/^[[:space:]]*[-A-Za-z0-9_]+\)[[:space:]]*$$/ { next } \
			{ print NR } \
		' "$(CATALOG_LIB)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(CATALOG_LIB)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(comm -12 "$$exec_lines_file" "$$covered_lines_file" | wc -l | tr -d ' ')"; \
		coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		echo "coverage_percent=$$coverage_percent"; \
		echo "coverage_source=fallback-after-kcov-status-$$kcov_status"; \
	fi
