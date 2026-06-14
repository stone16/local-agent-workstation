#!/usr/bin/env bash
set -euo pipefail

CATALOG_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CATALOG_DEFAULT_PATH="$(cd "$CATALOG_LIB_DIR/.." && pwd)/atoms/catalog.json"

catalog_usage() {
  cat <<'USAGE'
Usage: catalog.sh [--catalog PATH] <command> [args]

Commands:
  validate                 Validate catalog schema
  load                     Print catalog JSON
  list                     List all atoms as id, label, category, requirement
  list-by-category NAME    List atoms in a category
USAGE
}

catalog_require_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    echo "jq is required to read the atom catalog" >&2
    return 127
  fi
}

catalog_load() {
  local catalog_path="${1:-$CATALOG_DEFAULT_PATH}"

  catalog_require_jq
  if [[ ! -f "$catalog_path" ]]; then
    echo "catalog not found: $catalog_path" >&2
    return 1
  fi

  jq -e 'type == "array"' "$catalog_path" >/dev/null
  cat "$catalog_path"
}

catalog_validate() {
  local catalog_path="${1:-$CATALOG_DEFAULT_PATH}"
  local fields field filter

  catalog_require_jq
  if [[ ! -f "$catalog_path" ]]; then
    echo "catalog not found: $catalog_path" >&2
    return 1
  fi

  if ! jq -e 'type == "array" and length > 0' "$catalog_path" >/dev/null; then
    echo "catalog must be a non-empty JSON array" >&2
    return 1
  fi

  fields=(id label required category macos_strategy windows_strategy verify_cmd)
  for field in "${fields[@]}"; do
    case "$field" in
      required)
        filter='all(.[]; has("required") and (.required | type == "boolean"))'
        ;;
      *)
        filter="all(.[]; has(\"$field\") and (.$field | type == \"string\" and length > 0))"
        ;;
    esac

    if ! jq -e "$filter" "$catalog_path" >/dev/null; then
      echo "catalog field missing or invalid: $field" >&2
      return 1
    fi
  done

  if ! jq -e '([.[].id] | length) == ([.[].id] | unique | length)' "$catalog_path" >/dev/null; then
    echo "catalog ids must be unique" >&2
    return 1
  fi
}

catalog_list() {
  local catalog_path="${1:-$CATALOG_DEFAULT_PATH}"

  catalog_validate "$catalog_path" >/dev/null
  jq -r '.[] | [.id, .label, .category, (if .required then "required" else "optional" end)] | @tsv' "$catalog_path"
}

catalog_list_by_category() {
  local catalog_path="${1:-$CATALOG_DEFAULT_PATH}"
  local category="${2:-}"

  if [[ -z "$category" ]]; then
    echo "category is required" >&2
    return 2
  fi

  catalog_validate "$catalog_path" >/dev/null
  jq -r --arg category "$category" '.[] | select(.category == $category) | [.id, .label, .category, (if .required then "required" else "optional" end)] | @tsv' "$catalog_path"
}

catalog_main() {
  local catalog_path="$CATALOG_DEFAULT_PATH"
  local command_name

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --catalog)
        catalog_path="${2:-}"
        if [[ -z "$catalog_path" ]]; then
          echo "--catalog requires a path" >&2
          return 2
        fi
        shift 2
        ;;
      -h|--help)
        catalog_usage
        return 0
        ;;
      *)
        break
        ;;
    esac
  done

  command_name="${1:-}"
  if [[ -z "$command_name" ]]; then
    catalog_usage >&2
    return 2
  fi
  shift

  case "$command_name" in
    validate)
      catalog_validate "$catalog_path"
      ;;
    load)
      catalog_load "$catalog_path"
      ;;
    list)
      catalog_list "$catalog_path"
      ;;
    list-by-category)
      catalog_list_by_category "$catalog_path" "${1:-}"
      ;;
    *)
      echo "unknown command: $command_name" >&2
      catalog_usage >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  catalog_main "$@"
fi
