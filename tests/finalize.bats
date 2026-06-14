#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export REPO_ROOT
  export CATALOG="$REPO_ROOT/scripts/atoms/catalog.json"
  export FINALIZE_SH="$REPO_ROOT/scripts/finalize.sh"
  export FINALIZE_PS1="$REPO_ROOT/scripts/finalize.ps1"
  TEST_DIR="$(mktemp -d)"
  export TEST_DIR
  export STATE_FILE="$TEST_DIR/install-state.json"
}

teardown() {
  rm -rf "$TEST_DIR"
}

write_all_final_state() {
  jq '
    map({
      id: .id,
      label: .label,
      required: .required,
      category: .category,
      status: (if .required then "installed" else "declined" end),
      decision: (if .required then "installed" else "declined" end),
      detected_version: (if .required then "version ok" else null end),
      evidence: .verify_cmd,
      error: null,
      updated_at: "2026-06-13T00:00:00Z"
    })
  ' "$CATALOG" > "$STATE_FILE"
}

@test "finalize blocks one unseen atom and names it" {
  [ -x "$FINALIZE_SH" ]
  write_all_final_state
  jq 'map(if .id == "git" then .status = "unseen" else . end)' "$STATE_FILE" > "$STATE_FILE.tmp"
  mv "$STATE_FILE.tmp" "$STATE_FILE"

  run "$FINALIZE_SH" "$STATE_FILE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"blocking"* ]]
  [[ "$output" == *"git"* ]]
  [[ "$output" == *"unseen"* ]]
}

@test "finalize passes all-final state and prints every atom in checklist" {
  [ -x "$FINALIZE_SH" ]
  write_all_final_state

  run "$FINALIZE_SH" "$STATE_FILE"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Atom | Required | User saw it | Decision | Evidence"* ]]

  while IFS= read -r atom_id; do
    [[ "$output" == *"$atom_id"* ]]
  done < <(jq -r '.[].id' "$CATALOG")
}

@test "finalize fails closed when status is missing or unknown" {
  [ -x "$FINALIZE_SH" ]
  write_all_final_state
  jq 'map(if .id == "git" then del(.status) else . end)' "$STATE_FILE" > "$STATE_FILE.tmp"
  mv "$STATE_FILE.tmp" "$STATE_FILE"

  run "$FINALIZE_SH" "$STATE_FILE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"git"* ]]
  [[ "$output" == *"missing status"* ]]

  write_all_final_state
  jq 'map(if .id == "git" then .status = "mystery" else . end)' "$STATE_FILE" > "$STATE_FILE.tmp"
  mv "$STATE_FILE.tmp" "$STATE_FILE"

  run "$FINALIZE_SH" "$STATE_FILE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"git"* ]]
  [[ "$output" == *"unknown status"* ]]
}

@test "finalize rejects malformed state file with clear error" {
  [ -x "$FINALIZE_SH" ]
  printf '%s\n' '{"broken":' > "$STATE_FILE"

  run "$FINALIZE_SH" "$STATE_FILE"
  [ "$status" -ne 0 ]
  [[ "$output" == *"valid JSON"* ]]
}

@test "finalize ps1 mirrors gate and checklist structurally" {
  [ -f "$FINALIZE_PS1" ]

  if command -v pwsh >/dev/null 2>&1; then
    run pwsh -NoProfile -Command '
      $tokens = $null
      $errors = $null
      [System.Management.Automation.Language.Parser]::ParseFile($args[0], [ref]$tokens, [ref]$errors) > $null
      if ($errors.Count -gt 0) {
        $errors | ForEach-Object { $_.Message }
        exit 1
      }
    ' "$FINALIZE_PS1"
    [ "$status" -eq 0 ]
  else
    for token in \
      "unseen" \
      "detected-only" \
      "installing" \
      "Atom" \
      "Required" \
      "User saw it" \
      "Decision" \
      "Evidence" \
      "exit 1"; do
      grep -F "$token" "$FINALIZE_PS1"
    done
  fi
}
