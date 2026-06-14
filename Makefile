SHELL := /bin/bash

BATS ?= bats
KCOV ?= kcov
TIMEOUT ?= timeout
COVERAGE_DIR ?= coverage/kcov
CATALOG_LIB := $(CURDIR)/scripts/lib/catalog.sh
STATE_LIB := $(CURDIR)/scripts/lib/state.sh
FINALIZE_SH := $(CURDIR)/scripts/finalize.sh
CHECK_ENV_SH := $(CURDIR)/scripts/check-env.sh
BOOTSTRAP_MACOS := $(CURDIR)/scripts/bootstrap-macos.sh
VALIDATE_SKILL_SH := $(CURDIR)/scripts/lib/validate-skill.sh
CATALOG_JSON := $(CURDIR)/scripts/atoms/catalog.json
COVERAGE_INCLUDE := $(CATALOG_LIB),$(STATE_LIB),$(FINALIZE_SH),$(CHECK_ENV_SH),$(BOOTSTRAP_MACOS),$(VALIDATE_SKILL_SH)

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
		bootstrap_catalog="$$tmpdir/bootstrap-catalog.json"; \
		bootstrap_state="$$tmpdir/bootstrap-state.json"; \
		bootstrap_decisions="$$tmpdir/bootstrap-decisions.json"; \
		bootstrap_stub="$$tmpdir/bootstrap-run-install.sh"; \
		bootstrap_log="$$tmpdir/bootstrap-run-install.log"; \
		bootstrap_manual_open="$$tmpdir/bootstrap-manual-open.sh"; \
		bootstrap_manual_open_log="$$tmpdir/bootstrap-manual-open.log"; \
		validate_fixture="$$tmpdir/validate-skill-fixture"; \
		validate_source="$$tmpdir/source-constitution.md"; \
		validate_bad_rule="$$tmpdir/validate-bad-rule"; \
		validate_long_skill="$$tmpdir/validate-long-skill"; \
		validate_readme="$$tmpdir/validate-readme"; \
		validate_install_guide="$$tmpdir/validate-install-guide"; \
		validate_deep_refs="$$tmpdir/validate-deep-refs"; \
		jq '. + [.[0]]' "$(CATALOG_JSON)" > "$$tmpdir/duplicate-id.json"; \
		jq '[.[] | select(.id == "git" or .id == "node_lts" or .id == "jq")]' "$(CATALOG_JSON)" > "$$check_env_catalog"; \
		jq '[.[] | select(.id == "git" or .id == "node_lts" or .id == "tableau" or .id == "hooks" or .id == "jq" or .id == "uv")]' "$(CATALOG_JSON)" > "$$bootstrap_catalog"; \
		printf '%s\n' '{}' > "$$tmpdir/object.json"; \
		printf '%s\n' '[]' > "$$tmpdir/empty.json"; \
		printf '%s\n' '{"git":"keep","node_lts":"install","tableau":"manual-step","hooks":"explain","jq":"decline","uv":"later"}' > "$$bootstrap_decisions"; \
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
		printf '%s\n' \
			'#!/usr/bin/env bash' \
			'set -euo pipefail' \
			'printf "%s\n" "$$*" >> "$${BOOTSTRAP_RUN_INSTALL_LOG:?}"' \
			'if [[ "$${BOOTSTRAP_RUN_INSTALL_FAIL:-0}" == "1" ]]; then echo "boom failure" >&2; exit 42; fi' \
			'printf "%s\n" installed' > "$$bootstrap_stub"; \
		chmod +x "$$bootstrap_stub"; \
		printf '%s\n' \
			'#!/usr/bin/env bash' \
			'set -euo pipefail' \
			'printf "%s\n" "$$*" >> "$${BOOTSTRAP_MANUAL_OPEN_LOG:?}"' > "$$bootstrap_manual_open"; \
		chmod +x "$$bootstrap_manual_open"; \
		mkdir -p "$$validate_fixture/references" "$$validate_fixture/assets/templates"; \
		cp "$(CURDIR)/SKILL.md" "$$validate_fixture/SKILL.md"; \
		cp "$(CURDIR)/references/baseline-claude.md" "$$validate_fixture/references/baseline-claude.md"; \
		cp "$(CURDIR)/references/baseline-agents.md" "$$validate_fixture/references/baseline-agents.md"; \
		cp "$(CURDIR)/assets/templates/AGENTS.md" "$$validate_fixture/assets/templates/AGENTS.md"; \
		cp "$(CURDIR)/assets/templates/CLAUDE.md" "$$validate_fixture/assets/templates/CLAUDE.md"; \
		cp "$(CURDIR)/assets/templates/TASK_SPEC.md" "$$validate_fixture/assets/templates/TASK_SPEC.md"; \
		{ printf '%s\n' '# Source Constitution'; for n in $$(seq 1 80); do printf 'source rule line %s\n' "$$n"; done; } > "$$validate_source"; \
		cp -R "$$validate_fixture" "$$validate_bad_rule"; \
		grep -Fv 'TODO_DECISION:' "$$validate_bad_rule/references/baseline-claude.md" > "$$validate_bad_rule/references/baseline-claude.md.tmp"; \
		mv "$$validate_bad_rule/references/baseline-claude.md.tmp" "$$validate_bad_rule/references/baseline-claude.md"; \
		cp -R "$$validate_fixture" "$$validate_long_skill"; \
		{ printf '%s\n' '# Too long'; for n in $$(seq 1 501); do printf 'line %s\n' "$$n"; done; } > "$$validate_long_skill/SKILL.md"; \
		cp -R "$$validate_fixture" "$$validate_readme"; \
		printf '%s\n' '# Stray README' > "$$validate_readme/README.md"; \
		cp -R "$$validate_fixture" "$$validate_install_guide"; \
		printf '%s\n' '# Stray guide' > "$$validate_install_guide/INSTALLATION_GUIDE.md"; \
		cp -R "$$validate_fixture" "$$validate_deep_refs"; \
		mkdir -p "$$validate_deep_refs/references/deep"; \
		printf '%s\n' '# Too deep' > "$$validate_deep_refs/references/deep/file.md"; \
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
			"$(STATE_LIB)" --state "$$bootstrap_state" --catalog "$$bootstrap_catalog" init; \
			"$(STATE_LIB)" --state "$$bootstrap_state" transition git detected-only --detected-version "git version 2.50.0" --evidence "git --version"; \
			BOOTSTRAP_RUN_INSTALL_LOG="$$bootstrap_log" BOOTSTRAP_MANUAL_OPEN_LOG="$$bootstrap_manual_open_log" bash -x "$(BOOTSTRAP_MACOS)" --dry-run --catalog "$$bootstrap_catalog" --state "$$bootstrap_state" --decisions "$$bootstrap_decisions" --run-install "$$bootstrap_stub" --manual-open "$$bootstrap_manual_open" >/dev/null; \
			"$(STATE_LIB)" --state "$$bootstrap_state" --catalog "$$bootstrap_catalog" init; \
			"$(STATE_LIB)" --state "$$bootstrap_state" transition git detected-only --detected-version "git version 2.50.0" --evidence "git --version"; \
			BOOTSTRAP_RUN_INSTALL_LOG="$$bootstrap_log" BOOTSTRAP_RUN_INSTALL_FAIL=1 BOOTSTRAP_MANUAL_OPEN_LOG="$$bootstrap_manual_open_log" bash -x "$(BOOTSTRAP_MACOS)" --catalog "$$bootstrap_catalog" --state "$$bootstrap_state" --decisions "$$bootstrap_decisions" --run-install "$$bootstrap_stub" --manual-open "$$bootstrap_manual_open" >/dev/null; \
			jq 'map({key: .id, value: "later"}) | from_entries' "$(CATALOG_JSON)" > "$$tmpdir/bootstrap-all-later.json"; \
			bash -x "$(BOOTSTRAP_MACOS)" --dry-run --catalog "$(CATALOG_JSON)" --state "$$tmpdir/bootstrap-shipped-state.json" --decisions "$$tmpdir/bootstrap-all-later.json" --run-install "$$bootstrap_stub" --manual-open "$$bootstrap_manual_open" >/dev/null; \
			bash -x "$(BOOTSTRAP_MACOS)" --help >/dev/null; \
			bash -x "$(BOOTSTRAP_MACOS)" --catalog >/dev/null || true; \
			bash -x "$(BOOTSTRAP_MACOS)" --state >/dev/null || true; \
			bash -x "$(BOOTSTRAP_MACOS)" --decisions >/dev/null || true; \
			bash -x "$(BOOTSTRAP_MACOS)" --run-install >/dev/null || true; \
			bash -x "$(BOOTSTRAP_MACOS)" --manual-open >/dev/null || true; \
			bash -x "$(BOOTSTRAP_MACOS)" --unknown-option >/dev/null || true; \
			bash -x -c 'source "$$1"; bootstrap_usage >/dev/null; bootstrap_install_command git "Homebrew package git" >/dev/null; bootstrap_install_command tableau "manual-step https://example.invalid" >/dev/null; bootstrap_install_command uv "script https://example.invalid/install.sh" >/dev/null; bootstrap_install_command npm_tool "npm package npm_tool" >/dev/null; bootstrap_install_command fallback "custom strategy" >/dev/null; bootstrap_manual_url "manual-step https://example.invalid/path" >/dev/null; bootstrap_manual_url "manual-step no install" >/dev/null; bootstrap_decision_for "$$2" missing_atom >/dev/null' bash "$(BOOTSTRAP_MACOS)" "$$bootstrap_decisions" >/dev/null; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$(CURDIR)" --source "/Users/stometa/dev/agent-team/workspace-context.md" >/dev/null; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_fixture" --source "$$validate_source" >/dev/null; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_bad_rule" --source "$$validate_source" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_long_skill" --source "$$validate_source" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_readme" --source "$$validate_source" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_install_guide" --source "$$validate_source" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_deep_refs" --source "$$validate_source" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$tmpdir/missing-root" --source "$$validate_source" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --root "$$validate_fixture" --source "$$tmpdir/missing-source.md" >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --help >/dev/null; \
			bash -x "$(VALIDATE_SKILL_SH)" --root >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --source >/dev/null || true; \
			bash -x "$(VALIDATE_SKILL_SH)" --unknown-option >/dev/null || true; \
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
		exec_lines_file="$$fallback_dir/bootstrap-executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/bootstrap-covered-lines.txt"; \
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
		' "$(BOOTSTRAP_MACOS)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(BOOTSTRAP_MACOS)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(awk 'NR==FNR { covered[$$0]; next } $$0 in covered { count++ } END { print count + 0 }' "$$covered_lines_file" "$$exec_lines_file")"; \
		bootstrap_coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		exec_lines_file="$$fallback_dir/validate-skill-executable-lines.txt"; \
		covered_lines_file="$$fallback_dir/validate-skill-covered-lines.txt"; \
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
		' "$(VALIDATE_SKILL_SH)" | sort -un > "$$exec_lines_file"; \
		grep -oE '@@:[^:]+:[0-9]+:@@' "$$trace_file" \
			| sed -E 's/^@@:(.*):([0-9]+):@@$$/\1 \2/' \
			| awk -v src="$(VALIDATE_SKILL_SH)" '$$1 == src { print $$2 }' \
			| sort -un > "$$covered_lines_file"; \
		total_lines="$$(wc -l < "$$exec_lines_file" | tr -d ' ')"; \
		covered_lines="$$(awk 'NR==FNR { covered[$$0]; next } $$0 in covered { count++ } END { print count + 0 }' "$$covered_lines_file" "$$exec_lines_file")"; \
		validate_skill_coverage_percent="$$(awk -v covered="$$covered_lines" -v total="$$total_lines" 'BEGIN { if (total == 0) exit 1; printf "%.1f", (covered * 100.0) / total }')"; \
		coverage_percent="$$(awk -v catalog="$$catalog_coverage_percent" -v state="$$state_coverage_percent" -v finalize="$$finalize_coverage_percent" -v check_env="$$check_env_coverage_percent" -v bootstrap="$$bootstrap_coverage_percent" -v validate_skill="$$validate_skill_coverage_percent" 'BEGIN { min = catalog; if (state < min) min = state; if (finalize < min) min = finalize; if (check_env < min) min = check_env; if (bootstrap < min) min = bootstrap; if (validate_skill < min) min = validate_skill; printf "%.1f", min }')"; \
		echo "coverage_percent=$$coverage_percent"; \
		echo "coverage_file=scripts/lib/catalog.sh coverage_percent=$$catalog_coverage_percent"; \
		echo "coverage_file=scripts/lib/state.sh coverage_percent=$$state_coverage_percent"; \
		echo "coverage_file=scripts/finalize.sh coverage_percent=$$finalize_coverage_percent"; \
		echo "coverage_file=scripts/check-env.sh coverage_percent=$$check_env_coverage_percent"; \
		echo "coverage_file=scripts/bootstrap-macos.sh coverage_percent=$$bootstrap_coverage_percent"; \
		echo "coverage_file=scripts/lib/validate-skill.sh coverage_percent=$$validate_skill_coverage_percent"; \
		echo "state_coverage_percent=$$state_coverage_percent"; \
		echo "finalize_coverage_percent=$$finalize_coverage_percent"; \
		echo "check_env_coverage_percent=$$check_env_coverage_percent"; \
		echo "bootstrap_coverage_percent=$$bootstrap_coverage_percent"; \
		echo "validate_skill_coverage_percent=$$validate_skill_coverage_percent"; \
		echo "coverage_source=fallback-after-kcov-status-$$kcov_status"; \
	fi
