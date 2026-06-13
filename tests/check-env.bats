#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export REPO_ROOT
  export CHECK_ENV_SH="$REPO_ROOT/scripts/check-env.sh"
  export CHECK_ENV_PS1="$REPO_ROOT/scripts/check-env.ps1"
  TEST_DIR="$(mktemp -d)"
  export TEST_DIR
  export CATALOG="$TEST_DIR/catalog.json"
  export STATE_FILE="$TEST_DIR/install-state.json"
  export PROBE_SHIM="$TEST_DIR/probe-shim.sh"

  cat > "$CATALOG" <<'JSON'
[
  {
    "id": "git",
    "label": "Git",
    "required": true,
    "category": "foundation",
    "macos_strategy": "Homebrew or existing git-scm installer",
    "windows_strategy": "winget or Git for Windows installer",
    "verify_cmd": "git --version"
  },
  {
    "id": "node_lts",
    "label": "Node.js LTS + npm/npx",
    "required": true,
    "category": "runtime",
    "macos_strategy": "Homebrew node package or nvm fallback",
    "windows_strategy": "winget OpenJS.NodeJS.LTS or nvm-windows fallback",
    "verify_cmd": "node --version"
  },
  {
    "id": "jq",
    "label": "jq",
    "required": true,
    "category": "cli-tools",
    "macos_strategy": "Homebrew package jq",
    "windows_strategy": "winget jqlang.jq",
    "verify_cmd": "jq --version"
  }
]
JSON

  cat > "$PROBE_SHIM" <<'SH'
#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in
  os)
    printf '%s\n' "${CHECK_ENV_TEST_OS:-Darwin}"
    ;;
  arch)
    printf '%s\n' "${CHECK_ENV_TEST_ARCH:-arm64}"
    ;;
  version)
    atom_id="${2:-}"
    case "${CHECK_ENV_TEST_PROFILE:-apple}" in
      apple)
        case "$atom_id" in
          git) printf '%s\n' "git version 2.50.0" ;;
          node_lts) printf '%s\n' "v22.12.0" ;;
          *) exit 127 ;;
        esac
        ;;
      intel)
        case "$atom_id" in
          git) printf '%s\n' "git version 2.39.5" ;;
          *) exit 127 ;;
        esac
        ;;
      windows)
        case "$atom_id" in
          git) printf '%s\n' "git version 2.45.1.windows.1" ;;
          jq) printf '%s\n' "jq-1.7" ;;
          *) exit 127 ;;
        esac
        ;;
      garbage)
        case "$atom_id" in
          git) printf '%s\n' "garbage" ;;
          *) exit 127 ;;
        esac
        ;;
    esac
    ;;
  *)
    echo "unknown shim command: ${1:-}" >&2
    exit 2
    ;;
esac
SH
  chmod +x "$PROBE_SHIM"
}

teardown() {
  rm -rf "$TEST_DIR"
}

run_check_env() {
  "$CHECK_ENV_SH" --catalog "$CATALOG" --state "$STATE_FILE" --probe-shim "$PROBE_SHIM"
}

@test "check-env detects Apple Silicon, versions, missing atoms, state, and order" {
  [ -x "$CHECK_ENV_SH" ]

  export CHECK_ENV_TEST_OS=Darwin
  export CHECK_ENV_TEST_ARCH=arm64
  export CHECK_ENV_TEST_PROFILE=apple

  run run_check_env
  [ "$status" -eq 0 ]
  [[ "$output" == *"Environment: macos arm64"* ]]
  [[ "$output" == *"Install prefix: /opt/homebrew"* ]]
  [[ "$output" == *"git: git version 2.50.0"* ]]
  [[ "$output" == *"node_lts: v22.12.0"* ]]
  [[ "$output" == *"jq"* ]]
  [[ "$output" == *"Suggested install order"* ]]

  jq -e '
    (.[] | select(.id == "git") | .status == "detected-only" and .detected_version == "git version 2.50.0") and
    (.[] | select(.id == "node_lts") | .status == "detected-only" and .detected_version == "v22.12.0") and
    (.[] | select(.id == "jq") | .status == "unseen")
  ' "$STATE_FILE"
}

@test "check-env reaches Intel macOS arch branch and usr-local prefix" {
  [ -x "$CHECK_ENV_SH" ]

  export CHECK_ENV_TEST_OS=Darwin
  export CHECK_ENV_TEST_ARCH=x86_64
  export CHECK_ENV_TEST_PROFILE=intel

  run run_check_env
  [ "$status" -eq 0 ]
  [[ "$output" == *"Environment: macos x86_64"* ]]
  [[ "$output" == *"Install prefix: /usr/local"* ]]
  jq -e '.[] | select(.id == "git") | .status == "detected-only" and .detected_version == "git version 2.39.5"' "$STATE_FILE"
}

@test "check-env reaches Windows branch and winget suggested prefix" {
  [ -x "$CHECK_ENV_SH" ]

  export CHECK_ENV_TEST_OS=Windows_NT
  export CHECK_ENV_TEST_ARCH=AMD64
  export CHECK_ENV_TEST_PROFILE=windows

  run run_check_env
  [ "$status" -eq 0 ]
  [[ "$output" == *"Environment: windows x86_64"* ]]
  [[ "$output" == *"Install prefix: winget"* ]]
  [[ "$output" == *"jq: jq-1.7"* ]]
  jq -e '.[] | select(.id == "jq") | .status == "detected-only" and .detected_version == "jq-1.7"' "$STATE_FILE"
}

@test "check-env treats garbage version output as missing fault path" {
  [ -x "$CHECK_ENV_SH" ]

  export CHECK_ENV_TEST_OS=Darwin
  export CHECK_ENV_TEST_ARCH=arm64
  export CHECK_ENV_TEST_PROFILE=garbage

  run run_check_env
  [ "$status" -eq 0 ]
  [[ "$output" == *"invalid version output"* ]]
  [[ "$output" == *"git"* ]]
  jq -e '.[] | select(.id == "git") | .status == "unseen" and .detected_version == null' "$STATE_FILE"
}

@test "check-env ps1 mirrors detection structurally" {
  [ -f "$CHECK_ENV_PS1" ]

  if command -v pwsh >/dev/null 2>&1; then
    run pwsh -NoProfile -Command '
      $tokens = $null
      $errors = $null
      [System.Management.Automation.Language.Parser]::ParseFile($args[0], [ref]$tokens, [ref]$errors) > $null
      if ($errors.Count -gt 0) {
        $errors | ForEach-Object { $_.Message }
        exit 1
      }
    ' "$CHECK_ENV_PS1"
    [ "$status" -eq 0 ]
  else
    for token in \
      "OS" \
      "Architecture" \
      "winget" \
      "where.exe" \
      "detected-only" \
      "unseen" \
      "install-state.json"; do
      grep -F "$token" "$CHECK_ENV_PS1"
    done
  fi
}
