---
name: local-agent-workstation
description: Auditable macOS and Windows setup for a minimal local agent workstation.
---

# Local Agent Workstation

Use this skill when a user wants to prepare a machine for Codex, Claude Code,
model/provider switching, code search, document conversion, and the base skills
needed for agent work.

## Mandatory Workflow

1. Run `scripts/check-env.sh` first on macOS, or `scripts/check-env.ps1` first on
   Windows. This detects installed versions, missing atoms, platform, arch, and
   suggested order before any install action.
2. Review `references/install-matrix.md` and `references/option-catalog.md` when
   choosing install paths or explaining optional atoms.
3. Confirm every atom with the user before recording a bootstrap decision. Required
   atoms need a keep, install, decline, or decide-later decision; optional atoms
   must still be surfaced explicitly.
4. Run `scripts/bootstrap-macos.sh --dry-run` first to inspect the plan. Run the
   real bootstrap only after the plan matches the user's choices. On Windows, use
   `scripts/bootstrap-windows.ps1` as the mirrored workflow surface.
5. Run `scripts/finalize.sh` last on macOS, or `scripts/finalize.ps1` last on
   Windows. Finalize must prove every atom is in a final state and no atom remains
   `unseen`, `detected-only`, or `installing`.

## References

- Read `references/install-matrix.md` for required and optional atom install
  strategy notes.
- Read `references/option-catalog.md` before explaining optional tools.
- Read `references/prompts.md` when composing detect and confirm prompts.
- Read `references/baseline-claude.md` and `references/baseline-agents.md` before
  creating local `CLAUDE.md` or `AGENTS.md` files.

## Scripts

- `scripts/check-env.sh` / `scripts/check-env.ps1`: detect without installing.
- `scripts/bootstrap-macos.sh` / `scripts/bootstrap-windows.ps1`: show, confirm,
  and execute or explain atom decisions.
- `scripts/finalize.sh` / `scripts/finalize.ps1`: hard gate for completion.
- `scripts/lib/validate-skill.sh`: conformance check for this skill package.

## State

All atom state lives in `install-state.json`. The only valid final states are
`installed`, `already-present`, `declined`, `decide-later`, `failed`, and
`explained`. State mutations must go through `scripts/lib/state.sh`.
