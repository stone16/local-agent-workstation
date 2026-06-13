#!/usr/bin/env bash
set -euo pipefail

BOOTSTRAP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOTSTRAP_STATE_LIB="$BOOTSTRAP_DIR/lib/state.sh"
BOOTSTRAP_DEFAULT_CATALOG="$BOOTSTRAP_DIR/atoms/catalog.json"
BOOTSTRAP_DEFAULT_RUN_INSTALL="$BOOTSTRAP_DIR/lib/run-install.sh"

# shellcheck source=scripts/lib/state.sh
source "$BOOTSTRAP_STATE_LIB"

bootstrap_usage() {
  cat <<'USAGE'
Usage: bootstrap-macos.sh [--dry-run] [--catalog PATH] [--state PATH] [--decisions PATH] [--run-install PATH] [--manual-open PATH]

Iterate catalog atoms, surface recommendation prompts, record decisions, and
optionally execute install commands through scripts/lib/run-install.sh.
USAGE
}

bootstrap_require_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    echo "jq is required for bootstrap orchestration" >&2
    return 127
  fi
}

bootstrap_install_command() {
  local atom_id="$1"
  local strategy="$2"
  local package

  case "$strategy" in
    manual-step*)
      printf '%s\n' "$strategy"
      return 0
      ;;
    *"Homebrew cask "*)
      package="${strategy#*Homebrew cask }"
      package="${package%% *}"
      printf 'brew install --cask %s\n' "$package"
      return 0
      ;;
    *"Homebrew package "*)
      package="${strategy#*Homebrew package }"
      package="${package%% *}"
      printf 'brew install %s\n' "$package"
      return 0
      ;;
    *"Homebrew node package"*)
      printf '%s\n' "brew install node"
      return 0
      ;;
    *"Homebrew python package"*)
      printf '%s\n' "brew install python"
      return 0
      ;;
    *"Homebrew or existing git"*)
      printf '%s\n' "brew install git"
      return 0
      ;;
    script\ https://*|*" installer"*)
      printf 'manual-step %s\n' "$strategy"
      return 0
      ;;
    "npm package "*)
      package="${strategy#npm package }"
      package="${package%% *}"
      printf 'npm install -g %s\n' "$package"
      return 0
      ;;
    *Official*|*official*|*download*|*marketplace*|*Copy*|*copy*|*symlink*|*Explain*|*explain*|*extensions*|*MCP*|*release*)
      printf 'manual-step %s\n' "$strategy"
      return 0
      ;;
    *npm*)
      printf 'npm install -g %s\n' "$atom_id"
      return 0
      ;;
    *)
      printf 'brew install %s\n' "$atom_id"
      return 0
      ;;
  esac
}

bootstrap_manual_url() {
  local install_command="$1"
  local remainder

  case "$install_command" in
    manual-step\ http://*|manual-step\ https://*)
      remainder="${install_command#manual-step }"
      printf '%s\n' "${remainder%% *}"
      ;;
  esac
}

bootstrap_decision_for() {
  local decisions_path="$1"
  local atom_id="$2"

  jq -r --arg id "$atom_id" '.[$id] // "later"' "$decisions_path"
}

bootstrap_handle_manual_step() {
  local atom_id="$1"
  local decision="$2"
  local install_command="$3"
  local dry_run="$4"
  local manual_open="$5"
  local detected_version="${6:-}"
  local url open_error_file open_error_summary

  printf '%s\n' "$install_command"
  url="$(bootstrap_manual_url "$install_command")"

  if [[ -n "$url" ]]; then
    printf 'OPEN: %s\n' "$url"
    if [[ "$dry_run" != "true" ]]; then
      open_error_file="$(mktemp "${TMPDIR:-/tmp}/bootstrap-manual-open-error.XXXXXX")"
      if ! "$manual_open" "$url" >/dev/null 2>"$open_error_file"; then
        open_error_summary="$(head -n 5 "$open_error_file" | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
        rm -f "$open_error_file"
        [[ -n "$open_error_summary" ]] || open_error_summary="manual page open failed"
        bootstrap_transition_terminal "$atom_id" explained "$decision" "$install_command" "$detected_version" "$open_error_summary"
        printf '%s manual-step open failed: %s\n' "$atom_id" "$open_error_summary"
        return 0
      fi
      rm -f "$open_error_file"
    fi
  fi

  bootstrap_transition_terminal "$atom_id" explained "$decision" "$install_command" "$detected_version"
}

bootstrap_state_value() {
  local state_path="$1"
  local atom_id="$2"
  local field="$3"

  if [[ ! -f "$state_path" ]]; then
    printf '\n'
    return 0
  fi

  jq -r --arg id "$atom_id" --arg field "$field" 'first(.[] | select(.id == $id) | .[$field]) // ""' "$state_path"
}

bootstrap_transition_terminal() {
  local atom_id="$1"
  local status="$2"
  local decision="$3"
  local evidence="$4"
  local detected_version="${5:-}"
  local error_value="${6:-}"
  local args=( "$atom_id" "$status" --decision "$decision" --evidence "$evidence" )

  if [[ -n "$detected_version" ]]; then
    args+=( --detected-version "$detected_version" )
  fi
  if [[ -n "$error_value" ]]; then
    args+=( --error "$error_value" )
  fi

  state_transition "${args[@]}" >/dev/null
}

bootstrap_handle_install() {
  local atom_id="$1"
  local install_command="$2"
  local dry_run="$3"
  local run_install="$4"
  local err_file stderr_summary

  printf 'PLAN: %s\n' "$install_command"

  if [[ "$dry_run" == "true" ]]; then
    return 0
  fi

  state_transition "$atom_id" installing --decision install --evidence "$install_command" >/dev/null

  err_file="$(mktemp "${TMPDIR:-/tmp}/bootstrap-install-error.XXXXXX")"
  if "$run_install" "$install_command" >/dev/null 2>"$err_file"; then
    rm -f "$err_file"
    bootstrap_transition_terminal "$atom_id" installed install "$install_command"
    return 0
  fi

  stderr_summary="$(head -n 5 "$err_file" | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
  rm -f "$err_file"
  [[ -n "$stderr_summary" ]] || stderr_summary="install command failed"
  bootstrap_transition_terminal "$atom_id" failed install "$install_command" "" "$stderr_summary"
  printf '%s failed: %s\n' "$atom_id" "$stderr_summary"
}

bootstrap_print_dry_run_decision() {
  local atom_id="$1"
  local decision="$2"
  local install_command="$3"
  local current_status="$4"
  local url

  case "$decision" in
    keep)
      if [[ "$current_status" == "detected-only" ]]; then
        printf 'PLAN: keep existing %s\n' "$atom_id"
      else
        printf '%s cannot keep without a detected version; would record decide-later\n' "$atom_id"
      fi
      ;;
    install)
      if [[ "$install_command" == manual-step* ]]; then
        printf '%s\n' "$install_command"
        url="$(bootstrap_manual_url "$install_command")"
        [[ -z "$url" ]] || printf 'OPEN: %s\n' "$url"
      else
        printf 'PLAN: %s\n' "$install_command"
      fi
      ;;
    decline)
      printf 'PLAN: decline %s\n' "$atom_id"
      ;;
    later)
      printf 'PLAN: decide later for %s\n' "$atom_id"
      ;;
    explain|manual-step)
      printf '%s\n' "$install_command"
      url="$(bootstrap_manual_url "$install_command")"
      [[ -z "$url" ]] || printf 'OPEN: %s\n' "$url"
      ;;
    *)
      echo "unknown decision for $atom_id: $decision" >&2
      return 2
      ;;
  esac
}

bootstrap_process_atom() {
  local state_path="$1"
  local decisions_path="$2"
  local dry_run="$3"
  local run_install="$4"
  local manual_open="$5"
  local atom_id="$6"
  local label="$7"
  local required="$8"
  local strategy="$9"
  local verify_cmd="${10}"
  local current_status detected_version decision install_command recommendation

  current_status="$(bootstrap_state_value "$state_path" "$atom_id" status)"
  detected_version="$(bootstrap_state_value "$state_path" "$atom_id" detected_version)"
  decision="$(bootstrap_decision_for "$decisions_path" "$atom_id")"
  install_command="$(bootstrap_install_command "$atom_id" "$strategy")"

  if [[ "$current_status" == "detected-only" ]]; then
    recommendation="keep"
  elif [[ "$install_command" == manual-step* ]]; then
    recommendation="manual-step"
  else
    recommendation="install"
  fi

  printf 'Atom: %s (%s, required=%s)\n' "$atom_id" "$label" "$required"
  printf 'Detected version: %s\n' "${detected_version:-none}"
  printf 'Recommendation: %s\n' "$recommendation"
  printf 'Decision: %s\n' "$decision"

  if [[ "$dry_run" == "true" ]]; then
    bootstrap_print_dry_run_decision "$atom_id" "$decision" "$install_command" "$current_status"
    return 0
  fi

  case "$decision" in
    keep)
      if [[ "$current_status" == "detected-only" ]]; then
        bootstrap_transition_terminal "$atom_id" already-present keep "$verify_cmd" "$detected_version"
      else
        printf '%s cannot keep without a detected version; recording decide-later\n' "$atom_id"
        bootstrap_transition_terminal "$atom_id" decide-later keep "keep requires detected-only state" "$detected_version" "keep decision requires detected-only state"
      fi
      ;;
    install)
      if [[ "$install_command" == manual-step* ]]; then
        bootstrap_handle_manual_step "$atom_id" manual-step "$install_command" "$dry_run" "$manual_open" "$detected_version"
      else
        bootstrap_handle_install "$atom_id" "$install_command" "$dry_run" "$run_install"
      fi
      ;;
    decline)
      bootstrap_transition_terminal "$atom_id" declined decline "user choice" "$detected_version"
      ;;
    later)
      bootstrap_transition_terminal "$atom_id" decide-later later "user choice" "$detected_version"
      ;;
    explain|manual-step)
      bootstrap_handle_manual_step "$atom_id" "$decision" "$install_command" "$dry_run" "$manual_open" "$detected_version"
      ;;
    *)
      echo "unknown decision for $atom_id: $decision" >&2
      return 2
      ;;
  esac
}

bootstrap_run() {
  local catalog_path="$1"
  local state_path="$2"
  local decisions_path="$3"
  local dry_run="$4"
  local run_install="$5"
  local manual_open="$6"
  local atom_id label required strategy verify_cmd

  bootstrap_require_jq
  if [[ ! -f "$decisions_path" ]]; then
    echo "decisions file not found: $decisions_path" >&2
    return 1
  fi
  jq -e 'type == "object"' "$decisions_path" >/dev/null

  STATE_PATH="$state_path"
  STATE_CATALOG_PATH="$catalog_path"
  if [[ ! -f "$state_path" && "$dry_run" != "true" ]]; then
    state_init "$state_path" "$catalog_path"
  fi

  while IFS=$'\t' read -r atom_id label required strategy verify_cmd; do
    bootstrap_process_atom "$state_path" "$decisions_path" "$dry_run" "$run_install" "$manual_open" "$atom_id" "$label" "$required" "$strategy" "$verify_cmd"
  done < <(jq -r '.[] | [.id, .label, (.required | tostring), .macos_strategy, .verify_cmd] | @tsv' "$catalog_path")
}

bootstrap_main() {
  local catalog_path="$BOOTSTRAP_DEFAULT_CATALOG"
  local state_path="install-state.json"
  local decisions_path=""
  local dry_run=false
  local run_install="$BOOTSTRAP_DEFAULT_RUN_INSTALL"
  local manual_open="${BOOTSTRAP_MANUAL_OPEN:-open}"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run)
        dry_run=true
        shift
        ;;
      --catalog)
        catalog_path="${2:-}"
        [[ -n "$catalog_path" ]] || { echo "--catalog requires a path" >&2; return 2; }
        shift 2
        ;;
      --state)
        state_path="${2:-}"
        [[ -n "$state_path" ]] || { echo "--state requires a path" >&2; return 2; }
        shift 2
        ;;
      --decisions)
        decisions_path="${2:-}"
        [[ -n "$decisions_path" ]] || { echo "--decisions requires a path" >&2; return 2; }
        shift 2
        ;;
      --run-install)
        run_install="${2:-}"
        [[ -n "$run_install" ]] || { echo "--run-install requires a path" >&2; return 2; }
        shift 2
        ;;
      --manual-open)
        manual_open="${2:-}"
        [[ -n "$manual_open" ]] || { echo "--manual-open requires a path" >&2; return 2; }
        shift 2
        ;;
      -h|--help)
        bootstrap_usage
        return 0
        ;;
      *)
        echo "unknown option: $1" >&2
        bootstrap_usage >&2
        return 2
        ;;
    esac
  done

  if [[ -z "$decisions_path" ]]; then
    echo "--decisions is required for non-interactive bootstrap" >&2
    return 2
  fi

  bootstrap_run "$catalog_path" "$state_path" "$decisions_path" "$dry_run" "$run_install" "$manual_open"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  bootstrap_main "$@"
fi
