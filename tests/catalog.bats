#!/usr/bin/env bats

setup_file() {
  REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export REPO_ROOT
  export CATALOG="$REPO_ROOT/scripts/atoms/catalog.json"
  export CATALOG_SH="$REPO_ROOT/scripts/lib/catalog.sh"
  export INSTALL_MATRIX="$REPO_ROOT/references/install-matrix.md"
  export OPTION_CATALOG="$REPO_ROOT/references/option-catalog.md"
}

expected_ids() {
  printf '%s\n' \
    git \
    github_cli \
    node_lts \
    python3 \
    uv \
    ripgrep \
    fd \
    jq \
    pandoc \
    codex_cli \
    cc_switch \
    superpowers \
    base_skills \
    vscode \
    cursor \
    python_language_support \
    tableau \
    academic_research_skills \
    chrome_devtools_mcp \
    crawl4ai_mcp \
    hooks
}

required_ids() {
  printf '%s\n' \
    git \
    github_cli \
    node_lts \
    python3 \
    uv \
    ripgrep \
    fd \
    jq \
    pandoc \
    codex_cli \
    cc_switch \
    superpowers \
    base_skills
}

optional_ids() {
  printf '%s\n' \
    vscode \
    cursor \
    python_language_support \
    tableau \
    academic_research_skills \
    chrome_devtools_mcp \
    crawl4ai_mcp \
    hooks
}

@test "catalog contains exactly the required and optional design atoms with required schema" {
  [ -f "$CATALOG" ]

  actual="$(jq -r '.[].id' "$CATALOG" | sort | tr '\n' ' ' | sed 's/ $//')"
  expected="$(expected_ids | sort | tr '\n' ' ' | sed 's/ $//')"
  [ "$actual" = "$expected" ]

  jq -e '
    type == "array" and
    all(.[]; (
      (.id | type == "string" and length > 0) and
      (.label | type == "string" and length > 0) and
      (.required | type == "boolean") and
      (.category | type == "string" and length > 0) and
      (.macos_strategy | type == "string" and length > 0) and
      (.windows_strategy | type == "string" and length > 0) and
      (.verify_cmd | type == "string" and length > 0)
    ))
  ' "$CATALOG"

  while IFS= read -r atom_id; do
    jq -e --arg id "$atom_id" '.[] | select(.id == $id) | .required == true' "$CATALOG"
  done < <(required_ids)

  while IFS= read -r atom_id; do
    jq -e --arg id "$atom_id" '.[] | select(.id == $id) | .required == false' "$CATALOG"
  done < <(optional_ids)
}

@test "catalog CLI validates the shipped catalog and rejects a malformed fixture" {
  [ -x "$CATALOG_SH" ]

  run "$CATALOG_SH" validate
  [ "$status" -eq 0 ]

  tmpdir="$(mktemp -d)"
  jq 'map(if .id == "git" then del(.verify_cmd) else . end)' "$CATALOG" > "$tmpdir/missing-field.json"

  run "$CATALOG_SH" --catalog "$tmpdir/missing-field.json" validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"verify_cmd"* ]]
}

@test "catalog CLI rejects invalid catalog shapes and duplicate ids" {
  tmpdir="$(mktemp -d)"

  printf '%s\n' '{}' > "$tmpdir/object.json"
  run "$CATALOG_SH" --catalog "$tmpdir/object.json" validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"non-empty JSON array"* ]]

  printf '%s\n' '[]' > "$tmpdir/empty.json"
  run "$CATALOG_SH" --catalog "$tmpdir/empty.json" validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"non-empty JSON array"* ]]

  jq '. + [.[0]]' "$CATALOG" > "$tmpdir/duplicate-id.json"
  run "$CATALOG_SH" --catalog "$tmpdir/duplicate-id.json" validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"ids must be unique"* ]]
}

@test "catalog CLI handles usage and file errors clearly" {
  run "$CATALOG_SH"
  [ "$status" -eq 2 ]
  [[ "$output" == *"Usage: catalog.sh"* ]]

  run "$CATALOG_SH" --catalog
  [ "$status" -eq 2 ]
  [[ "$output" == *"--catalog requires a path"* ]]

  run "$CATALOG_SH" unknown-command
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown command: unknown-command"* ]]

  run "$CATALOG_SH" --catalog "$BATS_TEST_TMPDIR/missing.json" validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"catalog not found"* ]]

  run "$CATALOG_SH" list-by-category
  [ "$status" -eq 2 ]
  [[ "$output" == *"category is required"* ]]
}

@test "catalog CLI lists atoms and filters by category" {
  [ -x "$CATALOG_SH" ]

  run "$CATALOG_SH" load
  [ "$status" -eq 0 ]
  [[ "$output" == *'"id": "git"'* ]]

  run "$CATALOG_SH" list
  [ "$status" -eq 0 ]
  [[ "$output" == *$'git\tGit\tfoundation\trequired'* ]]
  [[ "$output" == *$'vscode\tVS Code\teditor\toptional'* ]]

  run "$CATALOG_SH" list-by-category foundation
  [ "$status" -eq 0 ]
  [[ "$output" == *$'git\tGit\tfoundation\trequired'* ]]
  [[ "$output" == *$'github_cli\tGitHub CLI\tfoundation\trequired'* ]]
  [[ "$output" != *"node_lts"* ]]
}

@test "catalog CLI prints help" {
  run "$CATALOG_SH" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Commands:"* ]]

  run "$CATALOG_SH" -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"list-by-category NAME"* ]]
}

@test "catalog library exposes sourceable load, validate, and list-by-category functions" {
  [ -f "$CATALOG_SH" ]

  run bash -c 'source "$1"; catalog_validate "$2"; catalog_load "$2" >/dev/null; catalog_list_by_category "$2" foundation' bash "$CATALOG_SH" "$CATALOG"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'git\tGit\tfoundation\trequired'* ]]
}

@test "reference documents render every atom with an official source and command or manual-step shape" {
  [ -f "$INSTALL_MATRIX" ]
  [ -f "$OPTION_CATALOG" ]

  while IFS= read -r atom_id; do
    for doc in "$INSTALL_MATRIX" "$OPTION_CATALOG"; do
      grep -F "| \`$atom_id\` |" "$doc"
      awk -v id="\`$atom_id\`" '
        $0 ~ "\\| " id " \\|" { in_atom = 1; found_url = ($0 ~ /https:\/\//); next }
        in_atom && /^#### `/ { exit }
        in_atom && /https:\/\// { found_url = 1 }
        in_atom && /```(sh|powershell)/ { found_command = 1 }
        in_atom && /manual-step/ { found_manual = 1 }
        END { exit !((found_command || found_manual) && found_url) }
      ' "$doc"
    done
  done < <(expected_ids)
}
