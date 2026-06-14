#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export REPO_ROOT
  export VALIDATE_SH="$REPO_ROOT/scripts/lib/validate-skill.sh"
  export AGENT_TEAM_SOURCE="/Users/stometa/dev/agent-team/workspace-context.md"
  TEST_DIR="$(mktemp -d)"
  export TEST_DIR
  export FIXTURE_ROOT="$TEST_DIR/skill"
  export SOURCE_CONSTITUTION="$TEST_DIR/source-constitution.md"
}

teardown() {
  rm -rf "$TEST_DIR"
}

write_source_constitution() {
  {
    echo "# Source Constitution"
    for n in $(seq 1 80); do
      echo "source rule line $n"
    done
  } > "$SOURCE_CONSTITUTION"
}

write_rule_doc() {
  local path="$1"

  cat > "$path" <<'MD'
# Baseline Rules

Never fabricate command output. If validation cannot be run, state that directly.

If you cannot run a command, say so explicitly and do not imply it passed.

Cite a file path and line number for every code claim.

Mark unresolved questions as `TODO_DECISION: <question> | options: <list>`.

Stay scoped to the current task and avoid unrelated rewrites.

Recommendations must include:

**Accepted choice**: the option selected.

**Rejected alternatives**: the alternatives considered.

**Constraint**: the fact that made the accepted choice viable.
MD
}

write_skill_file() {
  local path="$1"

  cat > "$path" <<'MD'
---
name: local-agent-workstation
description: Build and verify a local agent workstation from an auditable atom catalog.
---

# Local Agent Workstation

Run `scripts/check-env.sh` first to detect installed tools before changing anything.
Confirm every atom with the user before bootstrap decisions are recorded.
Run `scripts/finalize.sh` last to prove every atom reached a final state.

Read `references/install-matrix.md` and `references/option-catalog.md` when choosing install paths.
Run scripts from `scripts/` rather than copying commands by hand.
MD
}

write_templates() {
  local root="$1"

  mkdir -p "$root/assets/templates"
  printf '%s\n' '# AGENTS template' 'Use this as the agent baseline.' > "$root/assets/templates/AGENTS.md"
  printf '%s\n' '# CLAUDE template' 'Use this as the Claude baseline.' > "$root/assets/templates/CLAUDE.md"
  printf '%s\n' '# Task spec template' 'Describe goal, scope, acceptance, and verification.' > "$root/assets/templates/TASK_SPEC.md"
}

write_conformant_fixture() {
  local root="$FIXTURE_ROOT"

  write_source_constitution
  mkdir -p "$root/references" "$root/scripts/lib"
  write_skill_file "$root/SKILL.md"
  write_rule_doc "$root/references/baseline-claude.md"
  write_rule_doc "$root/references/baseline-agents.md"
  printf '%s\n' '# Install matrix' > "$root/references/install-matrix.md"
  printf '%s\n' '# Option catalog' > "$root/references/option-catalog.md"
  write_templates "$root"
}

@test "validate-skill passes the assembled repository" {
  [ -f "$AGENT_TEAM_SOURCE" ]

  run "$VALIDATE_SH" --root "$REPO_ROOT" --source "$AGENT_TEAM_SOURCE"
  [ "$status" -eq 0 ]
  [[ "$output" == *"VALIDATE_SKILL_OK"* ]]
}

@test "validate-skill passes a conformant fixture" {
  write_conformant_fixture

  run "$VALIDATE_SH" --root "$FIXTURE_ROOT" --source "$SOURCE_CONSTITUTION"
  [ "$status" -eq 0 ]
  [[ "$output" == *"VALIDATE_SKILL_OK"* ]]
}

@test "validate-skill rejects a baseline missing a distinct rule anchor" {
  write_conformant_fixture
  grep -Fv 'TODO_DECISION:' "$FIXTURE_ROOT/references/baseline-claude.md" > "$FIXTURE_ROOT/references/baseline-claude.md.tmp"
  mv "$FIXTURE_ROOT/references/baseline-claude.md.tmp" "$FIXTURE_ROOT/references/baseline-claude.md"

  run "$VALIDATE_SH" --root "$FIXTURE_ROOT" --source "$SOURCE_CONSTITUTION"
  [ "$status" -ne 0 ]
  [[ "$output" == *"baseline-claude.md missing rule: open_questions"* ]]
}

@test "validate-skill rejects SKILL.md over 500 lines" {
  write_conformant_fixture
  {
    echo "# Too long"
    for n in $(seq 1 501); do
      echo "line $n"
    done
  } > "$FIXTURE_ROOT/SKILL.md"

  run "$VALIDATE_SH" --root "$FIXTURE_ROOT" --source "$SOURCE_CONSTITUTION"
  [ "$status" -ne 0 ]
  [[ "$output" == *"SKILL.md must be fewer than 500 lines"* ]]
}

@test "validate-skill allows a root README" {
  write_conformant_fixture
  printf '%s\n' '# Project README' > "$FIXTURE_ROOT/README.md"

  run "$VALIDATE_SH" --root "$FIXTURE_ROOT" --source "$SOURCE_CONSTITUTION"
  [ "$status" -eq 0 ]
  [[ "$output" == *"VALIDATE_SKILL_OK"* ]]
}

@test "validate-skill rejects stray root INSTALLATION_GUIDE" {
  write_conformant_fixture
  printf '%s\n' '# Stray guide' > "$FIXTURE_ROOT/INSTALLATION_GUIDE.md"

  run "$VALIDATE_SH" --root "$FIXTURE_ROOT" --source "$SOURCE_CONSTITUTION"
  [ "$status" -ne 0 ]
  [[ "$output" == *"root INSTALLATION_GUIDE.md is not allowed"* ]]
}

@test "validate-skill rejects nested references content" {
  write_conformant_fixture
  mkdir -p "$FIXTURE_ROOT/references/deep"
  printf '%s\n' '# Too deep' > "$FIXTURE_ROOT/references/deep/file.md"

  run "$VALIDATE_SH" --root "$FIXTURE_ROOT" --source "$SOURCE_CONSTITUTION"
  [ "$status" -ne 0 ]
  [[ "$output" == *"references must be one directory level deep"* ]]
}
