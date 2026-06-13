#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export REPO_ROOT
  export BOOTSTRAP_SH="$REPO_ROOT/scripts/bootstrap-macos.sh"
  export BOOTSTRAP_PS1="$REPO_ROOT/scripts/bootstrap-windows.ps1"
  export RUN_INSTALL_SH="$REPO_ROOT/scripts/lib/run-install.sh"
  export PROMPTS_MD="$REPO_ROOT/references/prompts.md"
  export STATE_SH="$REPO_ROOT/scripts/lib/state.sh"
  export SHIPPED_CATALOG="$REPO_ROOT/scripts/atoms/catalog.json"
  TEST_DIR="$(mktemp -d)"
  export TEST_DIR
  export CATALOG="$TEST_DIR/catalog.json"
  export STATE_FILE="$TEST_DIR/install-state.json"
  export DECISIONS="$TEST_DIR/decisions.json"
  export RUN_INSTALL_STUB="$TEST_DIR/run-install-stub.sh"
  export RUN_INSTALL_LOG="$TEST_DIR/run-install.log"
  export MANUAL_OPEN_STUB="$TEST_DIR/manual-open-stub.sh"
  export MANUAL_OPEN_LOG="$TEST_DIR/manual-open.log"

  cat > "$CATALOG" <<'JSON'
[
  {
    "id": "git",
    "label": "Git",
    "required": true,
    "category": "foundation",
    "macos_strategy": "Homebrew package git",
    "windows_strategy": "winget Git.Git",
    "verify_cmd": "git --version"
  },
  {
    "id": "node_lts",
    "label": "Node.js LTS + npm/npx",
    "required": true,
    "category": "runtime",
    "macos_strategy": "Homebrew package node",
    "windows_strategy": "winget OpenJS.NodeJS.LTS",
    "verify_cmd": "node --version"
  },
  {
    "id": "tableau",
    "label": "Tableau",
    "required": false,
    "category": "optional-apps",
    "macos_strategy": "manual-step https://www.tableau.com/products/desktop/download",
    "windows_strategy": "manual-step https://www.tableau.com/products/desktop/download",
    "verify_cmd": "tableau --version"
  },
  {
    "id": "hooks",
    "label": "Hooks",
    "required": false,
    "category": "explain-only",
    "macos_strategy": "manual-step no install in v1",
    "windows_strategy": "manual-step no install in v1",
    "verify_cmd": "test -d hooks"
  },
  {
    "id": "jq",
    "label": "jq",
    "required": true,
    "category": "cli-tools",
    "macos_strategy": "Homebrew package jq",
    "windows_strategy": "winget jqlang.jq",
    "verify_cmd": "jq --version"
  },
  {
    "id": "uv",
    "label": "uv",
    "required": true,
    "category": "runtime",
    "macos_strategy": "script https://astral.sh/uv/install.sh",
    "windows_strategy": "PowerShell installer",
    "verify_cmd": "uv --version"
  }
]
JSON

  cat > "$RUN_INSTALL_STUB" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "${RUN_INSTALL_LOG:?}"
if [[ "${RUN_INSTALL_FAIL:-0}" == "1" ]]; then
  echo "boom failure" >&2
  exit 42
fi
printf '%s\n' "installed"
SH
  chmod +x "$RUN_INSTALL_STUB"

  cat > "$MANUAL_OPEN_STUB" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "${MANUAL_OPEN_LOG:?}"
SH
  chmod +x "$MANUAL_OPEN_STUB"
}

teardown() {
  rm -rf "$TEST_DIR"
}

init_fixture_state() {
  "$STATE_SH" --state "$STATE_FILE" --catalog "$CATALOG" init
  "$STATE_SH" --state "$STATE_FILE" transition git detected-only --detected-version "git version 2.50.0" --evidence "git --version"
}

@test "bootstrap dry-run prints decisions without mutating state or executing side effects" {
  [ -x "$BOOTSTRAP_SH" ]
  [ -x "$RUN_INSTALL_SH" ]
  init_fixture_state
  cat > "$DECISIONS" <<'JSON'
{
  "git": "keep",
  "node_lts": "install",
  "tableau": "manual-step",
  "hooks": "explain",
  "jq": "decline",
  "uv": "later"
}
JSON

  run "$BOOTSTRAP_SH" --dry-run --catalog "$CATALOG" --state "$STATE_FILE" --decisions "$DECISIONS" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"git version 2.50.0"* ]]
  [[ "$output" == *"node_lts"* ]]
  [[ "$output" == *"PLAN: brew install node"* ]]
  [[ "$output" == *"manual-step https://www.tableau.com/products/desktop/download"* ]]
  [[ ! -f "$RUN_INSTALL_LOG" ]]
  [[ ! -f "$MANUAL_OPEN_LOG" ]]

  jq -e '
    def atom($id): first(.[] | select(.id == $id));
    (atom("git").status == "detected-only" and atom("git").decision == null) and
    (atom("node_lts").status == "unseen") and
    (atom("tableau").status == "unseen") and
    (atom("hooks").status == "unseen") and
    (atom("jq").status == "unseen") and
    (atom("uv").status == "unseen")
  ' "$STATE_FILE"
}

@test "bootstrap real execution maps every decision and opens manual pages" {
  [ -x "$BOOTSTRAP_SH" ]
  init_fixture_state
  cat > "$DECISIONS" <<'JSON'
{
  "git": "keep",
  "node_lts": "install",
  "tableau": "manual-step",
  "hooks": "explain",
  "jq": "decline",
  "uv": "later"
}
JSON

  export RUN_INSTALL_LOG
  export MANUAL_OPEN_LOG
  run "$BOOTSTRAP_SH" --catalog "$CATALOG" --state "$STATE_FILE" --decisions "$DECISIONS" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"PLAN: brew install node"* ]]
  grep -F "brew install node" "$RUN_INSTALL_LOG"
  grep -F "https://www.tableau.com/products/desktop/download" "$MANUAL_OPEN_LOG"

  jq -e '
    (.[] | select(.id == "git") | .status == "already-present" and .decision == "keep") and
    (.[] | select(.id == "node_lts") | .status == "installed" and .decision == "install") and
    (.[] | select(.id == "tableau") | .status == "explained" and .decision == "manual-step") and
    (.[] | select(.id == "hooks") | .status == "explained" and .decision == "explain") and
    (.[] | select(.id == "jq") | .status == "declined" and .decision == "decline") and
    (.[] | select(.id == "uv") | .status == "decide-later" and .decision == "later")
  ' "$STATE_FILE"
}

@test "bootstrap real execution failure records failed status and stderr summary" {
  [ -x "$BOOTSTRAP_SH" ]
  init_fixture_state
  cat > "$DECISIONS" <<'JSON'
{
  "git": "keep",
  "node_lts": "install",
  "tableau": "manual-step",
  "hooks": "explain",
  "jq": "decline",
  "uv": "later"
}
JSON

  export RUN_INSTALL_LOG
  export RUN_INSTALL_FAIL=1
  export MANUAL_OPEN_LOG
  run "$BOOTSTRAP_SH" --catalog "$CATALOG" --state "$STATE_FILE" --decisions "$DECISIONS" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"node_lts failed"* ]]
  [[ -f "$RUN_INSTALL_LOG" ]]
  grep -F "https://www.tableau.com/products/desktop/download" "$MANUAL_OPEN_LOG"
  jq -e '.[] | select(.id == "node_lts") | .status == "failed" and .decision == "install" and (.error | contains("boom failure"))' "$STATE_FILE"
}

@test "bootstrap shipped install plans use catalog strategies instead of atom ids" {
  [ -x "$BOOTSTRAP_SH" ]
  state_file="$TEST_DIR/shipped-install-state.json"
  decisions="$TEST_DIR/shipped-install-decisions.json"
  jq '
    map({
      key: .id,
      value: (if .id == "node_lts" or .id == "vscode" or .id == "hooks" or .id == "github_cli" then "install" else "later" end)
    }) | from_entries
  ' "$SHIPPED_CATALOG" > "$decisions"

  run "$BOOTSTRAP_SH" --dry-run --catalog "$SHIPPED_CATALOG" --state "$state_file" --decisions "$decisions" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"PLAN: brew install node"* ]]
  [[ "$output" == *"PLAN: brew install gh"* ]]
  [[ "$output" == *"PLAN: brew install --cask visual-studio-code"* ]]
  [[ "$output" == *"manual-step Explain available hook patterns; do not install in v1"* ]]
  [[ "$output" != *"brew install node_lts"* ]]
  [[ "$output" != *"brew install vscode"* ]]
  [[ "$output" != *"brew install hooks"* ]]
  [[ ! -f "$state_file" ]]
}

@test "bootstrap dry-run reaches every shipped catalog atom" {
  [ -x "$BOOTSTRAP_SH" ]
  state_file="$TEST_DIR/shipped-state.json"
  decisions="$TEST_DIR/shipped-decisions.json"
  jq 'map({key: .id, value: "later"}) | from_entries' "$SHIPPED_CATALOG" > "$decisions"

  run "$BOOTSTRAP_SH" --dry-run --catalog "$SHIPPED_CATALOG" --state "$state_file" --decisions "$decisions" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]

  while IFS= read -r atom_id; do
    [[ "$output" == *"$atom_id"* ]]
  done < <(jq -r '.[].id' "$SHIPPED_CATALOG")
  [[ ! -f "$state_file" ]]
}

@test "bootstrap keep on unseen atom records decide-later and continues" {
  [ -x "$BOOTSTRAP_SH" ]
  "$STATE_SH" --state "$STATE_FILE" --catalog "$CATALOG" init
  cat > "$DECISIONS" <<'JSON'
{
  "git": "later",
  "node_lts": "install",
  "tableau": "later",
  "hooks": "later",
  "jq": "keep",
  "uv": "later"
}
JSON

  export RUN_INSTALL_LOG
  run "$BOOTSTRAP_SH" --catalog "$CATALOG" --state "$STATE_FILE" --decisions "$DECISIONS" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"jq cannot keep without a detected version"* ]]
  jq -e '
    (.[] | select(.id == "node_lts") | .status == "installed") and
    (.[] | select(.id == "jq") | .status == "decide-later" and .decision == "keep" and (.error | contains("detected-only")))
  ' "$STATE_FILE"
}

@test "bootstrap dry-run keep on unseen atom previews decide-later without mutation" {
  [ -x "$BOOTSTRAP_SH" ]
  "$STATE_SH" --state "$STATE_FILE" --catalog "$CATALOG" init
  cat > "$DECISIONS" <<'JSON'
{
  "git": "later",
  "node_lts": "later",
  "tableau": "later",
  "hooks": "later",
  "jq": "keep",
  "uv": "later"
}
JSON

  run "$BOOTSTRAP_SH" --dry-run --catalog "$CATALOG" --state "$STATE_FILE" --decisions "$DECISIONS" --run-install "$RUN_INSTALL_STUB" --manual-open "$MANUAL_OPEN_STUB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"jq cannot keep without a detected version; would record decide-later"* ]]
  [[ ! -f "$RUN_INSTALL_LOG" ]]
  [[ ! -f "$MANUAL_OPEN_LOG" ]]
  jq -e '.[] | select(.id == "jq") | .status == "unseen" and .decision == null' "$STATE_FILE"
}

@test "bootstrap windows ps1 mirrors priority and safe copy stance structurally" {
  [ -f "$BOOTSTRAP_PS1" ]

  if command -v pwsh >/dev/null 2>&1; then
    run pwsh -NoProfile -Command '
      $tokens = $null
      $errors = $null
      [System.Management.Automation.Language.Parser]::ParseFile($args[0], [ref]$tokens, [ref]$errors) > $null
      if ($errors.Count -gt 0) {
        $errors | ForEach-Object { $_.Message }
        exit 1
      }
    ' "$BOOTSTRAP_PS1"
    [ "$status" -eq 0 ]
  else
    for token in \
      "winget" \
      "official" \
      "PowerShell" \
      "npm" \
      "junction" \
      "copy" \
      "detected-only" \
      "manual-step"; do
      grep -F "$token" "$BOOTSTRAP_PS1"
    done
  fi
}

@test "bootstrap prompt references include detect and confirm templates" {
  [ -f "$PROMPTS_MD" ]
  grep -F "Detect prompt" "$PROMPTS_MD"
  grep -F "Confirm prompt" "$PROMPTS_MD"
  grep -F "installed versions" "$PROMPTS_MD"
  grep -F "keep / upgrade / skip" "$PROMPTS_MD"
}
