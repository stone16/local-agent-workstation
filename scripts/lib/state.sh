#!/usr/bin/env bash
set -euo pipefail

STATE_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DEFAULT_CATALOG_PATH="$(cd "$STATE_LIB_DIR/.." && pwd)/atoms/catalog.json"
: "${STATE_PATH:=install-state.json}"
: "${STATE_CATALOG_PATH:=$STATE_DEFAULT_CATALOG_PATH}"

state_usage() {
  cat <<'USAGE'
Usage: state.sh [--state PATH] [--catalog PATH] <command> [args]

Commands:
  init                                      Initialize install-state.json from catalog
  transition ATOM STATUS [metadata flags]   Transition one atom to a new status
  is-final ATOM                             Print true and exit 0 for final statuses

Metadata flags for transition:
  --decision VALUE
  --detected-version VALUE
  --evidence VALUE
  --error VALUE
USAGE
}

state_require_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    echo "jq is required to read and write install-state.json" >&2
    return 127
  fi
}

state_is_known_status() {
  case "${1:-}" in
    unseen|detected-only|installing|installed|already-present|declined|decide-later|failed|explained)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

state_status_is_final() {
  case "${1:-}" in
    installed|already-present|declined|decide-later|failed|explained)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

state_validate_catalog() {
  local catalog_path="${1:-$STATE_CATALOG_PATH}"

  state_require_jq
  if [[ ! -f "$catalog_path" ]]; then
    echo "catalog not found: $catalog_path" >&2
    return 1
  fi

  if ! jq -e '
    type == "array" and
    length > 0 and
    all(.[]; (
      (.id | type == "string" and length > 0) and
      (.label | type == "string" and length > 0) and
      (.required | type == "boolean") and
      (.category | type == "string" and length > 0)
    ))
  ' "$catalog_path" >/dev/null 2>&1; then
    echo "catalog must be a valid JSON array with id, label, required, and category fields" >&2
    return 1
  fi
}

state_validate_file() {
  local state_path="${1:-$STATE_PATH}"

  state_require_jq
  if [[ ! -f "$state_path" ]]; then
    echo "state file not found: $state_path" >&2
    return 1
  fi

  if ! jq -e 'type == "array"' "$state_path" >/dev/null 2>&1; then
    echo "state file must contain valid JSON array: $state_path" >&2
    return 1
  fi

  if ! jq -e '
    all(.[]; (
      (.id | type == "string" and length > 0) and
      has("status") and
      has("decision") and
      has("detected_version") and
      has("evidence") and
      has("error") and
      has("updated_at")
    ))
  ' "$state_path" >/dev/null 2>&1; then
    echo "state file has invalid atom records: $state_path" >&2
    return 1
  fi
}

state_write_atomic_from_stdin() {
  local state_path="${1:-$STATE_PATH}"
  local state_dir state_base tmp_file

  state_dir="$(dirname "$state_path")"
  state_base="$(basename "$state_path")"
  if [[ ! -d "$state_dir" ]]; then
    echo "state directory not found: $state_dir" >&2
    return 1
  fi

  tmp_file="$(mktemp "${state_dir}/.${state_base}.tmp.XXXXXX")"
  if ! cat > "$tmp_file"; then
    rm -f "$tmp_file"
    return 1
  fi

  if ! jq -e 'type == "array"' "$tmp_file" >/dev/null 2>&1; then
    rm -f "$tmp_file"
    echo "refusing to write invalid state JSON" >&2
    return 1
  fi

  mv "$tmp_file" "$state_path"
}

state_init() {
  local state_path="${1:-$STATE_PATH}"
  local catalog_path="${2:-$STATE_CATALOG_PATH}"

  state_validate_catalog "$catalog_path"
  jq '
    map({
      id: .id,
      label: .label,
      required: .required,
      category: .category,
      status: "unseen",
      decision: null,
      detected_version: null,
      evidence: null,
      error: null,
      updated_at: null
    })
  ' "$catalog_path" | state_write_atomic_from_stdin "$state_path"
}

state_atom_exists() {
  local state_path="${1:-$STATE_PATH}"
  local atom_id="${2:-}"

  jq -e --arg id "$atom_id" 'any(.[]; .id == $id)' "$state_path" >/dev/null
}

state_atom_status() {
  local state_path="${1:-$STATE_PATH}"
  local atom_id="${2:-}"

  jq -er --arg id "$atom_id" 'first(.[] | select(.id == $id) | .status) // empty' "$state_path"
}

state_transition_allowed() {
  local current_status="${1:-}"
  local target_status="${2:-}"

  case "$current_status" in
    unseen)
      case "$target_status" in
        detected-only|installing|declined|decide-later|explained) return 0 ;;
      esac
      ;;
    detected-only)
      case "$target_status" in
        already-present|installing|declined|decide-later|explained) return 0 ;;
      esac
      ;;
    installing)
      case "$target_status" in
        installed|failed) return 0 ;;
      esac
      ;;
  esac

  return 1
}

state_transition() {
  local atom_id="${1:-}"
  local target_status="${2:-}"
  local current_status updated_at
  local decision="" detected_version="" evidence="" error_value=""
  local decision_set=false detected_version_set=false evidence_set=false error_set=false

  if [[ -z "$atom_id" || -z "$target_status" ]]; then
    echo "transition requires ATOM and STATUS" >&2
    return 2
  fi
  shift 2

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --decision)
        decision="${2:-}"
        if [[ -z "$decision" ]]; then
          echo "--decision requires a value" >&2
          return 2
        fi
        decision_set=true
        shift 2
        ;;
      --detected-version)
        detected_version="${2:-}"
        if [[ -z "$detected_version" ]]; then
          echo "--detected-version requires a value" >&2
          return 2
        fi
        detected_version_set=true
        shift 2
        ;;
      --evidence)
        evidence="${2:-}"
        if [[ -z "$evidence" ]]; then
          echo "--evidence requires a value" >&2
          return 2
        fi
        evidence_set=true
        shift 2
        ;;
      --error)
        error_value="${2:-}"
        if [[ -z "$error_value" ]]; then
          echo "--error requires a value" >&2
          return 2
        fi
        error_set=true
        shift 2
        ;;
      *)
        echo "unknown transition option: $1" >&2
        return 2
        ;;
    esac
  done

  state_validate_file "$STATE_PATH"
  if ! state_is_known_status "$target_status"; then
    echo "unknown status: $target_status" >&2
    return 1
  fi
  if ! state_atom_exists "$STATE_PATH" "$atom_id"; then
    echo "unknown atom: $atom_id" >&2
    return 1
  fi

  current_status="$(state_atom_status "$STATE_PATH" "$atom_id")"
  if ! state_is_known_status "$current_status"; then
    echo "unknown status in state file for $atom_id: $current_status" >&2
    return 1
  fi

  if state_status_is_final "$current_status"; then
    echo "final state cannot transition: $atom_id is $current_status" >&2
    return 1
  fi

  if ! state_transition_allowed "$current_status" "$target_status"; then
    echo "illegal transition: $current_status -> $target_status for $atom_id" >&2
    return 1
  fi

  updated_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  jq \
    --arg id "$atom_id" \
    --arg status "$target_status" \
    --arg updated_at "$updated_at" \
    --arg decision "$decision" \
    --arg detected_version "$detected_version" \
    --arg evidence "$evidence" \
    --arg error_value "$error_value" \
    --argjson decision_set "$decision_set" \
    --argjson detected_version_set "$detected_version_set" \
    --argjson evidence_set "$evidence_set" \
    --argjson error_set "$error_set" \
    'map(if .id == $id then
      .status = $status
      | .updated_at = $updated_at
      | if $decision_set then .decision = $decision else . end
      | if $detected_version_set then .detected_version = $detected_version else . end
      | if $evidence_set then .evidence = $evidence else . end
      | if $error_set then .error = $error_value else . end
    else
      .
    end)' "$STATE_PATH" | state_write_atomic_from_stdin "$STATE_PATH"
}

state_is_final() {
  local atom_id="${1:-}"
  local current_status

  if [[ -z "$atom_id" ]]; then
    echo "is-final requires ATOM" >&2
    return 2
  fi

  state_validate_file "$STATE_PATH"
  if ! state_atom_exists "$STATE_PATH" "$atom_id"; then
    echo "unknown atom: $atom_id" >&2
    return 1
  fi

  current_status="$(state_atom_status "$STATE_PATH" "$atom_id")"
  if ! state_is_known_status "$current_status"; then
    echo "unknown status in state file for $atom_id: $current_status" >&2
    return 1
  fi

  if state_status_is_final "$current_status"; then
    echo "true"
    return 0
  fi

  echo "false"
  return 1
}

state_main() {
  local command_name

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --state)
        STATE_PATH="${2:-}"
        if [[ -z "$STATE_PATH" ]]; then
          echo "--state requires a path" >&2
          return 2
        fi
        shift 2
        ;;
      --catalog)
        STATE_CATALOG_PATH="${2:-}"
        if [[ -z "$STATE_CATALOG_PATH" ]]; then
          echo "--catalog requires a path" >&2
          return 2
        fi
        shift 2
        ;;
      -h|--help)
        state_usage
        return 0
        ;;
      *)
        break
        ;;
    esac
  done

  command_name="${1:-}"
  if [[ -z "$command_name" ]]; then
    state_usage >&2
    return 2
  fi
  shift

  case "$command_name" in
    init)
      state_init "$STATE_PATH" "$STATE_CATALOG_PATH"
      ;;
    transition)
      state_transition "$@"
      ;;
    is-final)
      state_is_final "$@"
      ;;
    *)
      echo "unknown command: $command_name" >&2
      state_usage >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  state_main "$@"
fi
