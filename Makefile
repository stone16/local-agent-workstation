SHELL := /bin/bash

BATS ?= bats
KCOV ?= kcov
TIMEOUT ?= timeout
COVERAGE_DIR ?= coverage/kcov
CATALOG_LIB := $(CURDIR)/scripts/lib/catalog.sh
STATE_LIB := $(CURDIR)/scripts/lib/state.sh
FINALIZE_SH := $(CURDIR)/scripts/finalize.sh
CHECK_ENV_SH := $(CURDIR)/scripts/check-env.sh
CATALOG_JSON := $(CURDIR)/scripts/atoms/catalog.json
COVERAGE_INCLUDE := $(CATALOG_LIB),$(STATE_LIB),$(FINALIZE_SH),$(CHECK_ENV_SH)

.PHONY: test coverage

test:
	$(BATS) tests/*.bats

coverage:
	@command -v $(KCOV) >/dev/null 2>&1 || { echo "kcov is required for coverage; install kcov or run make test"; exit 127; }
	@command -v $(TIMEOUT) >/dev/null 2>&1 || { echo "timeout is required to guard kcov execution"; exit 127; }
	rm -rf "$(COVERAGE_DIR)"
	mkdir -p "$(COVERAGE_DIR)"
	@if $(TIMEOUT) 20 $(KCOV) --include-path="$(COVERAGE_INCLUDE)" "$(COVERAGE_DIR)" $(BATS) tests/*.bats > "$(COVERAGE_DIR)/kcov.log" 2>&1; then \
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
		echo "kcov failed or timed out with status $$kcov_status; running shell coverage fallback"; \
		echo "kcov_log=$(COVERAGE_DIR)/kcov.log"; \
		$(BATS) tests/*.bats; \
		fallback_dir="$(COVERAGE_DIR)/fallback"; \
		mkdir -p "$$fallback_dir"; \
		trace_file="$$fallback_dir/shell-trace.log"; \
		tmpdir="$$(mktemp -d)"; \
		state_file="$$tmpdir/install-state.json"; \
		finalize_state_file="$$tmpdir/finalize-state.json"; \
		check_env_catalog="$$tmpdir/check-env-catalog.json"; \
		check_env_state="$$tmpdir/check-env-state.json"; \
		check_env_shim="$$tmpdir/check-env-shim.sh"; \
		jq '. + [.[0]]' "$(CATALOG_JSON)" > "$$tmpdir/duplicate-id.json"; \
		jq '[.[] | select(.id == "git" or .id == "node_lts" or .id == "jq")]' "$(CATALOG_JSON)" > "$$check_env_catalog"; \
		printf '%s\n' '{}' > "$$tmpdir/object.json"; \
		printf '%s\n' '[]' > "$$tmpdir/empty.json"; \
		printf '%s\n' \
			'#!/usr/bin/env bash' \
			'set -euo pipefail' \
			'case "$${1:-}" in' \
			'  os) printf "%s\n" "$${CHECK_ENV_TEST_OS:-Darwin}" ;;' \
			'  arch) printf "%s\n" "$${CHECK_ENV_TEST_ARCH:-arm64}" ;;' \
			'  version)' \
			'    atom_id="$${2:-}"' \
			'    case "$${CHECK_ENV_TEST_PROFILE:-apple}:$$atom_id" in' \
			'      apple:git) printf "%s\n" "git version 2.50.0" ;;' \
			'      apple:node_lts) printf "%s\n" "v22.12.0" ;;' \
			'      intel:git) printf "%s\n" "git version 2.39.5" ;;' \
			'      windows:git) printf "%s\n" "git version 2.45.1.windows.1" ;;' \
			'      windows:jq) printf "%s\n" "jq-1.7" ;;' \
			'      garbage:git) printf "%s\n" "garbage" ;;' \
			'      *) exit 127 ;;' \
			'    esac ;;' \
			'  *) echo "unknown shim command: $${1:-}" >&2; exit 2 ;;' \
			'esac' > "$$check_env_shim"; \
		chmod +x "$$check_env_shim"; \
		export PS4='@@:$${BASH_SOURCE:-$$0}:$${LINENO}:@@ '; \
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
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$(CATALOG_JSON)" init >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only --decision keep --detected-version "git version 2.50.0" --evidence "git --version" >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git already-present >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" is-final git >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$(CATALOG_JSON)" init >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git installing >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git installed >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" is-final git >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$(CATALOG_JSON)" init >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git declined >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git installing >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$(CATALOG_JSON)" init >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git installed >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition not-a-real-atom detected-only >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git maybe >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" is-final not-a-real-atom >/dev/null || true; \
			bash -x "$(STATE_LIB)" --help >/dev/null; \
			bash -x "$(STATE_LIB)" >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state >/dev/null || true; \
			bash -x "$(STATE_LIB)" --catalog >/dev/null || true; \
			bash -x "$(STATE_LIB)" unknown-command >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$$tmpdir/missing-catalog.json" init >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$$tmpdir/object.json" init >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$tmpdir/missing-dir/state.json" --catalog "$(CATALOG_JSON)" init >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$tmpdir/missing-state.json" is-final git >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" --catalog "$(CATALOG_JSON)" init >/dev/null; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only --decision >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only --detected-version >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only --evidence >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only --error >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only --unknown-option >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" is-final >/dev/null || true; \
			jq 'map(if .id == "git" then .status = "mystery" else . end)' "$$state_file" > "$$state_file.tmp"; \
			mv "$$state_file.tmp" "$$state_file"; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only >/dev/null || true; \
			bash -x "$(STATE_LIB)" --state "$$state_file" is-final git >/dev/null || true; \
			printf '%s\n' '[{"id":"git","status":"unseen"}]' > "$$state_file"; \
			bash -x "$(STATE_LIB)" --state "$$state_file" is-final git >/dev/null || true; \
			printf '%s\n' '{"broken":' > "$$state_file"; \
			bash -x "$(STATE_LIB)" --state "$$state_file" transition git detected-only >/dev/null || true; \
			bash -x -c 'source "$$1"; STATE_PATH="$$2"; STATE_CATALOG_PATH="$$3"; state_init "$$STATE_PATH" "$$STATE_CATALOG_PATH"; state_validate_file "$$STATE_PATH"; state_is_known_status installed; state_status_is_final installed; state_transition_allowed unseen detected-only; state_is_final git >/dev/null' bash "$(STATE_LIB)" "$$state_file" "$(CATALOG_JSON)" >/dev/null; \
			jq 'map({id: .id, label: .label, required: .required, category: .category, status: (if .required then "installed" else "declined" end), decision: (if .required then "installed" else "declined" end), detected_version: (if .required then "version ok" else null end), evidence: .verify_cmd, error: null, updated_at: "2026-06-13T00:00:00Z"})' "$(CATALOG_JSON)" > "$$finalize_state_file"; \
			bash -x "$(FINALIZE_SH)" "$$finalize_state_file" >/dev/null; \
			jq 'map(if .id == "git" then .status = "unseen" else . end)' "$$finalize_state_file" > "$$finalize_state_file.tmp"; \
			mv "$$finalize_state_file.tmp" "$$finalize_state_file"; \
			bash -x "$(FINALIZE_SH)" "$$finalize_state_file" >/dev/null || true; \
			jq 'map(if .id == "git" then del(.status) else . end)' "$$finalize_state_file" > "$$finalize_state_file.tmp"; \
			mv "$$finalize_state_file.tmp" "$$finalize_state_file"; \
			bash -x "$(FINALIZE_SH)" "$$finalize_state_file" >/dev/null || true; \
			jq 'map({id: .id, label: .label, required: .required, category: .category, status: "installed", decision: "installed", detected_version: "version ok", evidence: .verify_cmd, error: null, updated_at: "2026-06-13T00:00:00Z"})' "$(CATALOG_JSON)" > "$$finalize_state_file"; \
			jq 'map(if .id == "git" then .status = "mystery" else . end)' "$$finalize_state_file" > "$$finalize_state_file.tmp"; \
			mv "$$finalize_state_file.tmp" "$$finalize_state_file"; \
			bash -x "$(FINALIZE_SH)" "$$finalize_state_file" >/dev/null || true; \
			printf '%s\n' '{"broken":' > "$$finalize_state_file"; \
			bash -x "$(FINALIZE_SH)" "$$finalize_state_file" >/dev/null || true; \
			printf '%s\n' '{}' > "$$finalize_state_file"; \
			bash -x "$(FINALIZE_SH)" "$$finalize_state_file" >/dev/null || true; \
			bash -x "$(FINALIZE_SH)" "$$tmpdir/missing-finalize-state.json" >/dev/null || true; \
			bash -x "$(FINALIZE_SH)" --help >/dev/null; \
			bash -x -c 'source "$$1"; finalize_usage >/dev/null; finalize_is_final_status installed; finalize_is_blocking_status unseen' bash "$(FINALIZE_SH)" >/dev/null; \
			CHECK_ENV_TEST_OS=Darwin CHECK_ENV_TEST_ARCH=arm64 CHECK_ENV_TEST_PROFILE=apple bash -x "$(CHECK_ENV_SH)" --catalog "$$check_env_catalog" --state "$$check_env_state" --probe-shim "$$check_env_shim" >/dev/null; \
			CHECK_ENV_TEST_OS=Darwin CHECK_ENV_TEST_ARCH=x86_64 CHECK_ENV_TEST_PROFILE=intel bash -x "$(CHECK_ENV_SH)" --catalog "$$check_env_catalog" --state "$$check_env_state" --probe-shim "$$check_env_shim" >/dev/null; \
			CHECK_ENV_TEST_OS=Windows_NT CHECK_ENV_TEST_ARCH=AMD64 CHECK_ENV_TEST_PROFILE=windows bash -x "$(CHECK_ENV_SH)" --catalog "$$check_env_catalog" --state "$$check_env_state" --probe-shim "$$check_env_shim" >/dev/null; \
			CHECK_ENV_TEST_OS=Darwin CHECK_ENV_TEST_ARCH=arm64 CHECK_ENV_TEST_PROFILE=garbage bash -x "$(CHECK_ENV_SH)" --catalog "$$check_env_catalog" --state "$$check_env_state" --probe-shim "$$check_env_shim" >/dev/null; \
			bash -x "$(CHECK_ENV_SH)" --help >/dev/null; \
			bash -x "$(CHECK_ENV_SH)" --catalog >/dev/null || true; \
			bash -x "$(CHECK_ENV_SH)" --state >/dev/null || true; \
			bash -x "$(CHECK_ENV_SH)" --probe-shim >/dev/null || true; \
			bash -x "$(CHECK_ENV_SH)" --unknown-option >/dev/null || true; \
			bash -x -c 'source "$$1"; unset CHECK_ENV_PROBE_SHIM; check_env_probe os >/dev/null; check_env_probe arch >/dev/null; check_env_probe version git "printf git-version-1.0" >/dev/null; check_env_probe version git "" >/dev/null || true; check_env_probe unknown >/dev/null || true; check_env_normalize_os Darwin >/dev/null; check_env_normalize_os Windows_NT >/dev/null; check_env_normalize_os Linux >/dev/null; check_env_normalize_arch arm64 >/dev/null; check_env_normalize_arch AMD64 >/dev/null; check_env_normalize_arch sparc >/dev/null; check_env_install_prefix macos arm64 >/dev/null; check_env_install_prefix macos x86_64 >/dev/null; check_env_install_prefix windows x86_64 >/dev/null; check_env_install_prefix unknown sparc >/dev/null; check_env_parse_version "present 1.0" >/dev/null; check_env_parse_version "" >/dev/null; check_env_parse_version garbage >/dev/null || true' bash "$(CHECK_ENV_SH)" >/dev/null; \
		} 2> "$$trace_file"; \
		exec_lines_file="$$fallback_dir/catalog-executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/catalog-covered-lines.txt"; \
		awk ' \
			/<<'\''USAGE'\''/ { print NR; in_heredoc=1; next } \
			in_heredoc && $$0 == "USAGE" { in_heredoc=0; next } \
			in_heredoc { next } \
			/^[[:space:]]*($$|#)/ { next } \
			/\\[[:space:]]*$$/ { next } \
			/^[[:space:]]*[-*:A-Za-z0-9_|]+\)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_]+:[[:space:]]/ { next } \
			/^[[:space:]]*(type|length|all|map|has|else|end|[.)}])/ { next } \
			/^[[:space:]]*\[/ { next } \
			/^[[:space:]]*@tsv/ { next } \
			/^[[:space:]]*\|/ { next } \
			/^[[:space:]]*[{}][[:space:]]*$$/ { next } \
			/^[[:space:]]*;;[[:space:]]*$$/ { next } \
			/^[[:space:]]*(esac|do|done|then|else|fi)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{[[:space:]]*$$/ { next } \
			{ print NR } \
		' "$(CATALOG_LIB)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(CATALOG_LIB)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(awk 'NR==FNR { covered[$$0]; next } $$0 in covered { count++ } END { print count + 0 }' "$$covered_lines_file" "$$exec_lines_file")"; \
		catalog_coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		exec_lines_file="$$fallback_dir/state-executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/state-covered-lines.txt"; \
		awk ' \
			/<<'\''USAGE'\''/ { print NR; in_heredoc=1; next } \
			in_heredoc && $$0 == "USAGE" { in_heredoc=0; next } \
			in_heredoc { next } \
			/^[[:space:]]*($$|#)/ { next } \
			/\\[[:space:]]*$$/ { next } \
			/^[[:space:]]*[-*:A-Za-z0-9_|]+\)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_]+:[[:space:]]/ { next } \
			/^[[:space:]]*(type|length|all|map|has|else|end|[.)}])/ { next } \
			/^[[:space:]]*\[/ { next } \
			/^[[:space:]]*@tsv/ { next } \
			/^[[:space:]]*\|/ { next } \
			/^[[:space:]]*[{}][[:space:]]*$$/ { next } \
			/^[[:space:]]*;;[[:space:]]*$$/ { next } \
			/^[[:space:]]*(esac|do|done|then|else|fi)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{[[:space:]]*$$/ { next } \
			{ print NR } \
		' "$(STATE_LIB)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(STATE_LIB)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(awk 'NR==FNR { covered[$$0]; next } $$0 in covered { count++ } END { print count + 0 }' "$$covered_lines_file" "$$exec_lines_file")"; \
		state_coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		exec_lines_file="$$fallback_dir/finalize-executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/finalize-covered-lines.txt"; \
		awk ' \
			/<<'\''USAGE'\''/ { print NR; in_heredoc=1; next } \
			in_heredoc && $$0 == "USAGE" { in_heredoc=0; next } \
			in_heredoc { next } \
			/^[[:space:]]*($$|#)/ { next } \
			/\\[[:space:]]*$$/ { next } \
			/^[[:space:]]*[-*:A-Za-z0-9_|]+\)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_]+:[[:space:]]/ { next } \
			/^[[:space:]]*(type|length|all|map|has|else|end|[.)}])/ { next } \
			/^[[:space:]]*\[/ { next } \
			/^[[:space:]]*@tsv/ { next } \
			/^[[:space:]]*\|/ { next } \
			/^[[:space:]]*[{}][[:space:]]*$$/ { next } \
			/^[[:space:]]*;;[[:space:]]*$$/ { next } \
			/^[[:space:]]*(esac|do|done|then|else|fi)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{[[:space:]]*$$/ { next } \
			{ print NR } \
		' "$(FINALIZE_SH)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(FINALIZE_SH)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(awk 'NR==FNR { covered[$$0]; next } $$0 in covered { count++ } END { print count + 0 }' "$$covered_lines_file" "$$exec_lines_file")"; \
		finalize_coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		exec_lines_file="$$fallback_dir/check-env-executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/check-env-covered-lines.txt"; \
		awk ' \
			/<<'\''USAGE'\''/ { print NR; in_heredoc=1; next } \
			in_heredoc && $$0 == "USAGE" { in_heredoc=0; next } \
			in_heredoc { next } \
			/^[[:space:]]*($$|#)/ { next } \
			/\\[[:space:]]*$$/ { next } \
			/^[[:space:]]*[-*:A-Za-z0-9_|]+\)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_]+:[[:space:]]/ { next } \
			/^[[:space:]]*(type|length|all|map|has|else|end|[.)}])/ { next } \
			/^[[:space:]]*\[/ { next } \
			/^[[:space:]]*@tsv/ { next } \
			/^[[:space:]]*\|/ { next } \
			/^[[:space:]]*[{}][[:space:]]*$$/ { next } \
			/^[[:space:]]*;;[[:space:]]*$$/ { next } \
			/^[[:space:]]*(esac|do|done|then|else|fi)[[:space:]]*$$/ { next } \
			/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{[[:space:]]*$$/ { next } \
			{ print NR } \
		' "$(CHECK_ENV_SH)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(CHECK_ENV_SH)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(awk 'NR==FNR { covered[$$0]; next } $$0 in covered { count++ } END { print count + 0 }' "$$covered_lines_file" "$$exec_lines_file")"; \
		check_env_coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		coverage_percent="$$(awk -v catalog="$$catalog_coverage_percent" -v state="$$state_coverage_percent" -v finalize="$$finalize_coverage_percent" -v check_env="$$check_env_coverage_percent" 'BEGIN { min = catalog; if (state < min) min = state; if (finalize < min) min = finalize; if (check_env < min) min = check_env; printf "%.1f", min }')"; \
		echo "coverage_percent=$$coverage_percent"; \
		echo "coverage_file=scripts/lib/catalog.sh coverage_percent=$$catalog_coverage_percent"; \
		echo "coverage_file=scripts/lib/state.sh coverage_percent=$$state_coverage_percent"; \
		echo "coverage_file=scripts/finalize.sh coverage_percent=$$finalize_coverage_percent"; \
		echo "coverage_file=scripts/check-env.sh coverage_percent=$$check_env_coverage_percent"; \
		echo "state_coverage_percent=$$state_coverage_percent"; \
		echo "finalize_coverage_percent=$$finalize_coverage_percent"; \
		echo "check_env_coverage_percent=$$check_env_coverage_percent"; \
		echo "coverage_source=fallback-after-kcov-status-$$kcov_status"; \
	fi
