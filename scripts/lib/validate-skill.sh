#!/usr/bin/env bash
set -euo pipefail

VALIDATE_SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VALIDATE_DEFAULT_ROOT="$(cd "$VALIDATE_SKILL_DIR/../.." && pwd)"
VALIDATE_DEFAULT_SOURCE="/Users/stometa/dev/agent-team/workspace-context.md"

validate_usage() {
  cat <<'USAGE'
Usage: validate-skill.sh [--root PATH] [--source PATH]

Validate the local-agent-workstation skill surface, baseline docs, templates,
and reference layout.
USAGE
}

validate_error() {
  printf '%s\n' "$1"
  return 1
}

validate_file_exists() {
  local path="$1"
  local label="$2"

  [[ -f "$path" ]] || validate_error "$label is required: $path"
}

validate_non_empty_file() {
  local path="$1"
  local label="$2"

  validate_file_exists "$path" "$label"
  [[ -s "$path" ]] || validate_error "$label must be non-empty: $path"
}

validate_contains_fixed() {
  local path="$1"
  local phrase="$2"
  local message="$3"

  grep -Fq "$phrase" "$path" || validate_error "$message"
}

validate_contains_regex() {
  local path="$1"
  local pattern="$2"
  local message="$3"

  grep -Eiq "$pattern" "$path" || validate_error "$message"
}

validate_no_root_guides() {
  local root="$1"

  # README.md is allowed at the repository root as the conventional entry point.
  # Other long-form guides must still live under references/ so that SKILL.md stays
  # the single skill entry surface (progressive disclosure).
  [[ ! -e "$root/INSTALLATION_GUIDE.md" ]] || validate_error "root INSTALLATION_GUIDE.md is not allowed"
}

validate_skill_file() {
  local root="$1"
  local skill_path="$root/SKILL.md"
  local line_count

  validate_non_empty_file "$skill_path" "SKILL.md"
  line_count="$(wc -l < "$skill_path" | tr -d ' ')"
  (( line_count < 500 )) || validate_error "SKILL.md must be fewer than 500 lines"

  validate_contains_regex "$skill_path" 'check-env.*first|first.*check-env' "SKILL.md must say to run check-env first"
  validate_contains_fixed "$skill_path" "Confirm every atom" "SKILL.md must say to confirm every atom"
  validate_contains_regex "$skill_path" 'finalize.*last|last.*finalize' "SKILL.md must say to run finalize last"
  validate_contains_fixed "$skill_path" "references/" "SKILL.md must say when to read references"
  validate_contains_fixed "$skill_path" "scripts/" "SKILL.md must say when to run scripts"
}

validate_references_depth() {
  local root="$1"
  local references_dir="$root/references"

  [[ -d "$references_dir" ]] || validate_error "references directory is required"
  if find "$references_dir" -mindepth 1 -type d -print -quit | grep -q .; then
    validate_error "references must be one directory level deep"
  fi
  if find "$references_dir" -mindepth 2 -print -quit | grep -q .; then
    validate_error "references must be one directory level deep"
  fi
}

validate_baseline_rules() {
  local baseline_path="$1"
  local baseline_label="$2"
  local source_path="$3"
  local baseline_lines source_lines

  validate_non_empty_file "$baseline_path" "$baseline_label"
  validate_non_empty_file "$source_path" "source constitution"

  baseline_lines="$(wc -l < "$baseline_path" | tr -d ' ')"
  source_lines="$(wc -l < "$source_path" | tr -d ' ')"
  (( baseline_lines < source_lines )) || validate_error "$baseline_label must be trimmed relative to source constitution"

  validate_contains_fixed "$baseline_path" "Never fabricate command output" "$baseline_label missing rule: no_fabricated_output"
  validate_contains_fixed "$baseline_path" "If you cannot run a command, say so explicitly" "$baseline_label missing rule: say_if_not_run"
  validate_contains_fixed "$baseline_path" "file path and line number" "$baseline_label missing rule: file_line_code_claims"
  validate_contains_fixed "$baseline_path" "TODO_DECISION:" "$baseline_label missing rule: open_questions"
  validate_contains_fixed "$baseline_path" "Stay scoped" "$baseline_label missing rule: keep_scope"
  validate_contains_fixed "$baseline_path" "**Accepted choice**:" "$baseline_label missing rule: recommendation_decision_format"
  validate_contains_fixed "$baseline_path" "**Rejected alternatives**:" "$baseline_label missing rule: recommendation_decision_format"
  validate_contains_fixed "$baseline_path" "**Constraint**:" "$baseline_label missing rule: recommendation_decision_format"
}

validate_baselines() {
  local root="$1"
  local source_path="$2"

  validate_baseline_rules "$root/references/baseline-claude.md" "baseline-claude.md" "$source_path"
  validate_baseline_rules "$root/references/baseline-agents.md" "baseline-agents.md" "$source_path"
}

validate_templates() {
  local root="$1"
  local template_dir="$root/assets/templates"

  [[ -d "$template_dir" ]] || validate_error "assets/templates directory is required"
  validate_non_empty_file "$template_dir/AGENTS.md" "assets/templates/AGENTS.md"
  validate_non_empty_file "$template_dir/CLAUDE.md" "assets/templates/CLAUDE.md"
  validate_non_empty_file "$template_dir/TASK_SPEC.md" "assets/templates/TASK_SPEC.md"
}

validate_skill_surface() {
  local root="$1"
  local source_path="$2"

  [[ -d "$root" ]] || validate_error "root directory not found: $root"
  validate_no_root_guides "$root"
  validate_skill_file "$root"
  validate_references_depth "$root"
  validate_baselines "$root" "$source_path"
  validate_templates "$root"
  printf 'VALIDATE_SKILL_OK root=%s\n' "$root"
}

validate_main() {
  local root="$VALIDATE_DEFAULT_ROOT"
  local source_path="$VALIDATE_DEFAULT_SOURCE"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --root)
        root="${2:-}"
        [[ -n "$root" ]] || { echo "--root requires a path" >&2; return 2; }
        shift 2
        ;;
      --source)
        source_path="${2:-}"
        [[ -n "$source_path" ]] || { echo "--source requires a path" >&2; return 2; }
        shift 2
        ;;
      -h|--help)
        validate_usage
        return 0
        ;;
      *)
        echo "unknown option: $1" >&2
        validate_usage >&2
        return 2
        ;;
    esac
  done

  validate_skill_surface "$root" "$source_path"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  validate_main "$@"
fi
