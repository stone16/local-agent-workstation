#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export REPO_ROOT
  export CATALOG="$REPO_ROOT/scripts/atoms/catalog.json"
  export STATE_SH="$REPO_ROOT/scripts/lib/state.sh"
  TEST_DIR="$(mktemp -d)"
  export TEST_DIR
  export STATE_FILE="$TEST_DIR/install-state.json"
}

teardown() {
  rm -rf "$TEST_DIR"
}

init_state() {
  "$STATE_SH" --state "$STATE_FILE" --catalog "$CATALOG" init
}

set_atom_status() {
  local atom_id="$1"
  local status="$2"
  local tmp_file="$STATE_FILE.tmp"
  jq --arg id "$atom_id" --arg status "$status" \
    'map(if .id == $id then .status = $status else . end)' \
    "$STATE_FILE" > "$tmp_file"
  mv "$tmp_file" "$STATE_FILE"
}

@test "state init writes every catalog atom as unseen with schema fields" {
  [ -x "$STATE_SH" ]

  run "$STATE_SH" --state "$STATE_FILE" --catalog "$CATALOG" init
  [ "$status" -eq 0 ]
  [ -f "$STATE_FILE" ]

  catalog_count="$(jq 'length' "$CATALOG")"
  state_count="$(jq 'length' "$STATE_FILE")"
  [ "$state_count" -eq "$catalog_count" ]

  jq -e '
    all(.[]; (
      (.id | type == "string" and length > 0) and
      (.label | type == "string" and length > 0) and
      (.required | type == "boolean") and
      (.category | type == "string" and length > 0) and
      (.status == "unseen") and
      has("decision") and
      has("detected_version") and
      has("evidence") and
      has("error") and
      has("updated_at")
    ))
  ' "$STATE_FILE"
}

@test "state transition accepts every legal transition" {
  [ -x "$STATE_SH" ]

  # Legal from unseen.
  for target in detected-only installing declined decide-later explained; do
    init_state
    run "$STATE_SH" --state "$STATE_FILE" transition git "$target"
    [ "$status" -eq 0 ]
    [ "$(jq -r '.[] | select(.id == "git") | .status' "$STATE_FILE")" = "$target" ]
  done

  # Legal from detected-only.
  for target in already-present installing declined decide-later explained; do
    init_state
    "$STATE_SH" --state "$STATE_FILE" transition git detected-only
    run "$STATE_SH" --state "$STATE_FILE" transition git "$target"
    [ "$status" -eq 0 ]
    [ "$(jq -r '.[] | select(.id == "git") | .status' "$STATE_FILE")" = "$target" ]
  done

  # Legal from installing.
  for target in installed failed; do
    init_state
    "$STATE_SH" --state "$STATE_FILE" transition git installing
    run "$STATE_SH" --state "$STATE_FILE" transition git "$target"
    [ "$status" -eq 0 ]
    [ "$(jq -r '.[] | select(.id == "git") | .status' "$STATE_FILE")" = "$target" ]
  done
}

@test "state transition rejects illegal transitions" {
  init_state

  run "$STATE_SH" --state "$STATE_FILE" transition git installed
  [ "$status" -ne 0 ]
  [[ "$output" == *"illegal transition"* ]]

  "$STATE_SH" --state "$STATE_FILE" transition git detected-only
  run "$STATE_SH" --state "$STATE_FILE" transition git installed
  [ "$status" -ne 0 ]
  [[ "$output" == *"illegal transition"* ]]

  "$STATE_SH" --state "$STATE_FILE" transition git declined
  run "$STATE_SH" --state "$STATE_FILE" transition git installing
  [ "$status" -ne 0 ]
  [[ "$output" == *"final state"* ]]

  init_state
  "$STATE_SH" --state "$STATE_FILE" transition git installing
  run "$STATE_SH" --state "$STATE_FILE" transition git already-present
  [ "$status" -ne 0 ]
  [[ "$output" == *"illegal transition"* ]]
}

@test "state is-final classifies final and non-final states" {
  init_state

  for final_status in installed already-present declined decide-later failed explained; do
    set_atom_status git "$final_status"
    run "$STATE_SH" --state "$STATE_FILE" is-final git
    [ "$status" -eq 0 ]
    [[ "$output" == *"true"* ]]
  done

  for open_status in unseen detected-only installing; do
    set_atom_status git "$open_status"
    run "$STATE_SH" --state "$STATE_FILE" is-final git
    [ "$status" -eq 1 ]
    [[ "$output" == *"false"* ]]
  done
}

@test "state transition round-trips metadata fields and writes updated_at" {
  init_state

  run "$STATE_SH" --state "$STATE_FILE" transition git detected-only \
    --decision keep \
    --detected-version "git version 2.50.0" \
    --evidence "git --version"
  [ "$status" -eq 0 ]

  jq -e '
    .[] | select(.id == "git") |
    .status == "detected-only" and
    .decision == "keep" and
    .detected_version == "git version 2.50.0" and
    .evidence == "git --version" and
    .error == null and
    (.updated_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T"))
  ' "$STATE_FILE"

  run "$STATE_SH" --state "$STATE_FILE" transition git installing
  [ "$status" -eq 0 ]
  run "$STATE_SH" --state "$STATE_FILE" transition git failed --error "brew failed"
  [ "$status" -eq 0 ]
  jq -e '.[] | select(.id == "git") | .status == "failed" and .error == "brew failed"' "$STATE_FILE"
}

@test "state atomic writer rejects malformed JSON without replacing previous state" {
  init_state
  before_checksum="$(shasum -a 256 "$STATE_FILE" | awk '{print $1}')"

  run bash -c '
    source "$1"
    STATE_PATH="$2"
    printf "%s\n" "{\"broken\":" | state_write_atomic_from_stdin "$STATE_PATH"
  ' bash "$STATE_SH" "$STATE_FILE"
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing to write invalid state JSON"* ]]
  after_checksum="$(shasum -a 256 "$STATE_FILE" | awk '{print $1}')"
  [ "$after_checksum" = "$before_checksum" ]
}

@test "state rejects unknown atoms, unknown statuses, and malformed state files" {
  init_state

  run "$STATE_SH" --state "$STATE_FILE" transition not-a-real-atom detected-only
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown atom"* ]]

  run "$STATE_SH" --state "$STATE_FILE" transition git maybe
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown status"* ]]

  printf '%s\n' '{"broken":' > "$STATE_FILE"
  run "$STATE_SH" --state "$STATE_FILE" transition git detected-only
  [ "$status" -ne 0 ]
  [[ "$output" == *"valid JSON"* ]]
}
