#!/usr/bin/env bash
set -euo pipefail

CHECK_ENV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK_ENV_STATE_LIB="$CHECK_ENV_DIR/lib/state.sh"
CHECK_ENV_DEFAULT_CATALOG="$CHECK_ENV_DIR/atoms/catalog.json"

# shellcheck source=scripts/lib/state.sh
source "$CHECK_ENV_STATE_LIB"

check_env_usage() {
  cat <<'USAGE'
Usage: check-env.sh [--catalog PATH] [--state PATH] [--probe-shim PATH]

Detect OS, architecture, and installed atom versions without installing anything.
USAGE
}

check_env_probe() {
  if [[ -n "${CHECK_ENV_PROBE_SHIM:-}" ]]; then
    "$CHECK_ENV_PROBE_SHIM" "$@"
    return
  fi

  local probe_kind="${1:-}"
  shift || true

  case "$probe_kind" in
    os)
      uname -s
      ;;
    arch)
      uname -m
      ;;
    version)
      local atom_id="${1:-}"
      local verify_cmd="${2:-}"
      if [[ -z "$atom_id" || -z "$verify_cmd" ]]; then
        echo "version probe requires atom id and verify command" >&2
        return 2
      fi
      bash -lc "$verify_cmd"
      ;;
    *)
      echo "unknown probe kind: $probe_kind" >&2
      return 2
      ;;
  esac
}

check_env_normalize_os() {
  local raw_os="${1:-}"

  case "$raw_os" in
    Darwin)
      echo "macos"
      ;;
    Windows_NT|MINGW*|MSYS*|CYGWIN*)
      echo "windows"
      ;;
    *)
      echo "unknown"
      ;;
  esac
}

check_env_normalize_arch() {
  local raw_arch="${1:-}"
  local lower_arch

  lower_arch="$(printf '%s' "$raw_arch" | tr '[:upper:]' '[:lower:]')"
  case "$lower_arch" in
    arm64|aarch64)
      echo "arm64"
      ;;
    x86_64|amd64)
      echo "x86_64"
      ;;
    *)
      echo "$lower_arch"
      ;;
  esac
}

check_env_install_prefix() {
  local os_name="$1"
  local arch_name="$2"

  case "$os_name:$arch_name" in
    macos:arm64)
      echo "/opt/homebrew"
      ;;
    macos:x86_64)
      echo "/usr/local"
      ;;
    windows:*)
      echo "winget"
      ;;
    *)
      echo "unknown"
      ;;
  esac
}

check_env_parse_version() {
  local raw_output="${1:-}"
  local first_line lower_line

  first_line="$(printf '%s\n' "$raw_output" | awk 'NF { sub(/^[[:space:]]+/, ""); sub(/[[:space:]]+$/, ""); print; exit }')"
  if [[ -z "$first_line" ]]; then
    echo "present"
    return 0
  fi

  lower_line="$(printf '%s' "$first_line" | tr '[:upper:]' '[:lower:]')"
  case "$lower_line" in
    garbage|not-a-version|invalid|invalid\ *)
      echo "invalid version output: $first_line" >&2
      return 1
      ;;
  esac

  echo "$first_line"
}

check_env_detect() {
  local catalog_path="$1"
  local state_path="$2"
  local raw_os raw_arch os_name arch_name install_prefix
  local atom_id _label _required verify_cmd probe_output probe_status version
  local installed=()
  local missing=()
  local order=()

  raw_os="$(check_env_probe os)"
  raw_arch="$(check_env_probe arch)"
  os_name="$(check_env_normalize_os "$raw_os")"
  arch_name="$(check_env_normalize_arch "$raw_arch")"
  install_prefix="$(check_env_install_prefix "$os_name" "$arch_name")"

  STATE_PATH="$state_path"
  STATE_CATALOG_PATH="$catalog_path"
  state_init "$state_path" "$catalog_path"

  while IFS=$'\t' read -r atom_id _label _required verify_cmd; do
    if probe_output="$(check_env_probe version "$atom_id" "$verify_cmd" 2>&1)"; then
      probe_status=0
    else
      probe_status=$?
    fi

    if [[ "$probe_status" -eq 0 ]] && version="$(check_env_parse_version "$probe_output" 2>/dev/null)"; then
      state_transition "$atom_id" detected-only --detected-version "$version" --evidence "$verify_cmd" >/dev/null
      installed+=("$atom_id: $version")
      order+=("$atom_id: detected")
    else
      if [[ "$probe_status" -eq 0 ]]; then
        missing+=("$atom_id: invalid version output")
      else
        missing+=("$atom_id: missing")
      fi
      order+=("$atom_id: install via $install_prefix")
    fi
  done < <(jq -r '.[] | [.id, .label, (.required | tostring), .verify_cmd] | @tsv' "$catalog_path")

  printf 'Environment: %s %s\n' "$os_name" "$arch_name"
  printf 'Install prefix: %s\n' "$install_prefix"
  printf '%s\n' "Installed versions:"
  if ((${#installed[@]} == 0)); then
    printf '%s\n' "- none"
  else
    printf -- '- %s\n' "${installed[@]}"
  fi
  printf '%s\n' "Missing:"
  if ((${#missing[@]} == 0)); then
    printf '%s\n' "- none"
  else
    printf -- '- %s\n' "${missing[@]}"
  fi
  printf '%s\n' "Suggested install order:"
  if ((${#order[@]} == 0)); then
    printf '%s\n' "1. none"
  else
    local index=1
    local item
    for item in "${order[@]}"; do
      printf '%s. %s\n' "$index" "$item"
      index=$((index + 1))
    done
  fi
}

check_env_main() {
  local catalog_path="$CHECK_ENV_DEFAULT_CATALOG"
  local state_path="install-state.json"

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
      --state)
        state_path="${2:-}"
        if [[ -z "$state_path" ]]; then
          echo "--state requires a path" >&2
          return 2
        fi
        shift 2
        ;;
      --probe-shim)
        CHECK_ENV_PROBE_SHIM="${2:-}"
        if [[ -z "$CHECK_ENV_PROBE_SHIM" ]]; then
          echo "--probe-shim requires a path" >&2
          return 2
        fi
        shift 2
        ;;
      -h|--help)
        check_env_usage
        return 0
        ;;
      *)
        echo "unknown option: $1" >&2
        check_env_usage >&2
        return 2
        ;;
    esac
  done

  check_env_detect "$catalog_path" "$state_path"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  check_env_main "$@"
fi
