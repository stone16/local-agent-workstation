#!/usr/bin/env bash
set -euo pipefail

finalize_usage() {
  cat <<'USAGE'
Usage: finalize.sh [STATE_PATH]

Read install-state.json, block any non-final atom, and print the final checklist.
USAGE
}

finalize_require_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    echo "jq is required to read install-state.json" >&2
    return 127
  fi
}

finalize_is_final_status() {
  local status="${1:-}"

  case "$status" in
    installed|already-present|declined|decide-later|failed|explained)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

finalize_is_blocking_status() {
  local status="${1:-}"

  case "$status" in
    unseen|detected-only|installing)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

finalize_validate_state() {
  local state_path="$1"

  finalize_require_jq
  if [[ ! -f "$state_path" ]]; then
    echo "state file not found: $state_path" >&2
    return 1
  fi

  if ! jq -e 'type == "array"' "$state_path" >/dev/null 2>&1; then
    echo "state file must contain valid JSON array: $state_path" >&2
    return 1
  fi
}

finalize_collect_blockers() {
  local state_path="$1"
  local id status
  local blockers=()

  while IFS=$'\t' read -r id status; do
    id="${id:-<unknown>}"
    if [[ -z "$status" || "$status" == "__missing__" || "$status" == "null" ]]; then
      blockers+=("$id missing status")
    elif finalize_is_blocking_status "$status"; then
      blockers+=("$id status=$status")
    elif ! finalize_is_final_status "$status"; then
      blockers+=("$id unknown status=$status")
    fi
  done < <(jq -r '.[] | [(.id // "<unknown>"), (if has("status") then (.status // "null") else "__missing__" end)] | @tsv' "$state_path")

  if ((${#blockers[@]} > 0)); then
    printf '%s\n' "blocking atoms:"
    printf '%s\n' "${blockers[@]}"
    return 1
  fi
}

finalize_print_checklist() {
  local state_path="$1"

  printf '%s\n' "Atom | Required | User saw it | Decision | Evidence"
  printf '%s\n' "--- | --- | --- | --- | ---"
  jq -r '
    .[] |
    [
      (.id // "<unknown>"),
      (if .required == true then "yes" else "no" end),
      "yes",
      ((.decision // .status // "") | tostring),
      ((.evidence // .detected_version // .error // "") | tostring)
    ] |
    @tsv
  ' "$state_path" | while IFS=$'\t' read -r atom required user_saw decision evidence; do
    printf '%s | %s | %s | %s | %s\n' "$atom" "$required" "$user_saw" "$decision" "$evidence"
  done
}

finalize_main() {
  local state_path="${1:-install-state.json}"

  case "$state_path" in
    -h|--help)
      finalize_usage
      return 0
      ;;
  esac

  finalize_validate_state "$state_path"
  finalize_collect_blockers "$state_path"
  finalize_print_checklist "$state_path"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  finalize_main "$@"
fi
