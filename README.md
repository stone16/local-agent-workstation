# Local Agent Workstation

> An **auditable, cross-platform skill** that turns a fresh macOS or Windows
> machine into a working environment for coding agents (Claude Code, Codex,
> model/provider switching, fast code search, and document conversion) — without
> ever silently installing anything you did not approve.

This repository **is** an [Agent Skill](https://code.claude.com/docs/en/skills):
`SKILL.md` at the root is the entry point, `references/` holds the deep docs,
`scripts/` holds the executable logic, and `tests/` proves it all works. It is
designed to be dropped into Claude Code (or Codex) and invoked whenever you ask
an agent to "set up my machine for agent work."

---

## Table of Contents

- [(a) What It Does](#a-what-it-does)
- [(b) How It Works](#b-how-it-works)
- [Repository Layout](#repository-layout)
- [Installing the Skill Locally](#installing-the-skill-locally)
- [Using It](#using-it)
- [(c) How to Optimize & Extend](#c-how-to-optimize--extend)
- [Recommended Companion Skills](#recommended-companion-skills)
- [(d) References](#d-references)
- [Development & Testing](#development--testing)

---

## (a) What It Does

It provisions and **verifies** a minimal local agent workstation from a fixed
catalog of tools (the project calls each tool an **atom**). Every atom has a
detection command, a per-platform install strategy, and an auditable final
state — nothing is installed behind your back.

The catalog ships **13 required** and **8 optional** atoms
([`scripts/atoms/catalog.json`](scripts/atoms/catalog.json)):

| Category | Required atoms | Optional atoms |
|---|---|---|
| foundation | `git`, `github_cli` | — |
| runtime | `node_lts`, `python3`, `uv` | — |
| cli-tools | `ripgrep`, `fd`, `jq` | — |
| document-tools | `pandoc` | — |
| agent-cli | `codex_cli`, `cc_switch` | — |
| skills | `superpowers`, `base_skills` | `academic_research_skills` |
| editor | — | `vscode`, `cursor`, `python_language_support` |
| research-tools | — | `tableau` |
| mcp | — | `chrome_devtools_mcp`, `crawl4ai_mcp` |
| safety | — | `hooks` |

Key properties:

- **Two platforms, one workflow.** macOS uses `*.sh` scripts; Windows uses the
  mirrored `*.ps1` scripts. The bats suite asserts the PowerShell scripts mirror
  the shell scripts structurally, so the two surfaces cannot silently diverge.
- **Detect before you touch.** `check-env` reports installed versions, missing
  atoms, platform, arch, and a suggested install order *without changing
  anything*.
- **Dry-run before you install.** The bootstrap script prints the full plan
  first; the real run only happens once the plan matches your choices.
- **No silent privileged or login-walled installs.** Atoms shaped as
  `manual-step` (e.g. `cc_switch`, `tableau`, `superpowers`) open the official
  page and record *your* decision instead of guessing a package name.
- **A hard completion gate.** `finalize` fails closed unless every atom has
  reached a final state — no atom may remain `unseen`, `detected-only`, or
  `installing`.

---

## (b) How It Works

### The atom model

Each atom is a row in [`scripts/atoms/catalog.json`](scripts/atoms/catalog.json)
with this schema:

```jsonc
{
  "id": "ripgrep",                 // stable identifier
  "label": "ripgrep",             // human-facing name
  "required": true,                // required vs optional
  "category": "cli-tools",        // grouping
  "macos_strategy": "Homebrew package ripgrep",
  "windows_strategy": "winget BurntSushi.ripgrep.MSVC or cargo fallback",
  "verify_cmd": "rg --version"     // how to prove it is present
}
```

[`scripts/lib/catalog.sh`](scripts/lib/catalog.sh) loads, validates, and lists
the catalog; it rejects malformed shapes and duplicate ids so a broken catalog
can never reach the installer.

### The mandatory workflow

The skill enforces a strict order (see [`SKILL.md`](SKILL.md)):

```
1. check-env      → detect only, never install        (scripts/check-env.sh|.ps1)
2. review matrix  → read references/install-matrix.md + option-catalog.md
3. confirm        → every atom gets keep/install/decline/decide-later
4. bootstrap      → --dry-run first, then the real run (scripts/bootstrap-*.sh|.ps1)
5. finalize       → hard gate; prove every atom is final (scripts/finalize.sh|.ps1)
```

### The state machine

All progress lives in `install-state.json`, and **every** mutation must go
through [`scripts/lib/state.sh`](scripts/lib/state.sh), which enforces a finite
state machine. There are nine statuses; six are *final*
([`state.sh:44`](scripts/lib/state.sh:44)):

```
            ┌────────────┐
 unseen ───►│detected-only│───► already-present (final)
   │  │     └─────┬──────┘
   │  │           │
   │  └───────────┼──────────► declined / decide-later / explained (final)
   │              │
   └──────────────┴──────────► installing ──► installed (final)
                                          └──► failed    (final)
```

The transition table is whitelist-only
([`state.sh:170`](scripts/lib/state.sh:170)): any edge not listed is rejected,
final states can never transition again
([`state.sh:269`](scripts/lib/state.sh:269)), and writes are **atomic** — the
new state is written to a temp file and `mv`-d into place, validated as JSON
first, so an interrupted run never corrupts `install-state.json`
([`state.sh:109`](scripts/lib/state.sh:109)).

User decisions map onto these statuses deterministically
([`references/prompts.md`](references/prompts.md)):

| Decision | Resulting status |
|---|---|
| keep | `already-present` |
| install | `installed` (or `failed`) |
| decline | `declined` |
| later | `decide-later` |
| manual-step / explain | `explained` |

### Self-conformance

The skill validates **itself**. [`scripts/lib/validate-skill.sh`](scripts/lib/validate-skill.sh)
asserts that `SKILL.md` stays under 500 lines and names the workflow steps, that
`references/` is exactly one directory level deep, that the baseline docs carry
the anti-fabrication rules (e.g. *"Never fabricate command output"*), and that
the required templates exist. The full behaviour is pinned by **41 bats tests**
in [`tests/`](tests).

---

## Repository Layout

```
local-agent-workstation/
├── SKILL.md                     # skill entry point (the single source of truth)
├── README.md                    # this file
├── Makefile                     # `make test`, `make coverage`
├── scripts/
│   ├── check-env.sh / .ps1      # detect only
│   ├── bootstrap-macos.sh       # plan + execute (macOS)
│   ├── bootstrap-windows.ps1    # plan + execute (Windows)
│   ├── finalize.sh / .ps1       # completion gate
│   ├── atoms/catalog.json       # the atom catalog (source of truth)
│   └── lib/
│       ├── catalog.sh           # load / validate / list atoms
│       ├── state.sh             # the state machine
│       ├── run-install.sh       # install execution
│       └── validate-skill.sh    # self-conformance check
├── references/                  # progressive-disclosure docs (one level deep)
│   ├── install-matrix.md        # per-atom install/verify/source matrix
│   ├── option-catalog.md        # user-facing keep/install/decline view
│   ├── prompts.md               # detect & confirm prompt templates
│   ├── baseline-claude.md       # baseline CLAUDE.md rules
│   └── baseline-agents.md       # baseline AGENTS.md rules
├── assets/templates/            # CLAUDE.md / AGENTS.md / TASK_SPEC.md seeds
└── tests/                       # bats suite (41 tests)
```

---

## Installing the Skill Locally

### Prerequisites

To **run** the skill's scripts and tests you need:

| Tool | Why | Check |
|---|---|---|
| `bash` 4+ | scripts target bash | `bash --version` |
| `jq` | reads/writes `install-state.json` | `jq --version` |
| `git` | clone + the agent workflow | `git --version` |
| `bats` | run the test suite | `bats --version` |
| `make` | task runner | `make --version` |
| `shellcheck` (optional) | lint the shell scripts | `shellcheck --version` |
| `kcov` (optional) | coverage via `make coverage` | `kcov --version` |

On macOS: `brew install bash jq bats-core shellcheck kcov` (and `make` ships with
the Xcode command line tools).

### 1. Clone

```sh
git clone https://github.com/stone16/local-agent-workstation.git
cd local-agent-workstation
```

### 2. Install it as a skill

A skill is "installed" by placing its directory (the one containing `SKILL.md`)
under a skills path that your agent discovers.

**Claude Code — personal skill (available in every project):**

```sh
# Symlink so future `git pull`s keep the skill current:
ln -s "$(pwd)" ~/.claude/skills/local-agent-workstation

# …or copy it if you prefer a frozen snapshot:
# cp -R "$(pwd)" ~/.claude/skills/local-agent-workstation
```

**Claude Code — project skill (only this repo/project):**

```sh
mkdir -p .claude/skills
ln -s "$(pwd)" .claude/skills/local-agent-workstation
```

**Codex** uses `~/.codex/skills` / `~/.agents/skills` instead — the skill's own
verify commands look in those paths
([`catalog.json:108`](scripts/atoms/catalog.json:108),
[`catalog.json:117`](scripts/atoms/catalog.json:117)). Place the directory there
the same way.

Claude Code auto-discovers any `SKILL.md` under a skills directory via its
front-matter (`name` + `description`) and invokes it when your request matches —
e.g. *"prepare this machine for Codex and Claude Code."*

### 3. Verify the install

```sh
make test                              # all 41 bats tests should pass
# or run only the conformance check:
scripts/lib/validate-skill.sh --root . --source <path-to-your-constitution.md>
```

A green `VALIDATE_SKILL_OK` line (and `41 tests, 0 failures`) means the skill is
correctly assembled and ready to invoke.

> **Note on portability:** the validator defaults its `--source` to a
> machine-specific path ([`validate-skill.sh:6`](scripts/lib/validate-skill.sh:6)).
> On a different machine, pass `--source` explicitly (see
> [How to Optimize](#c-how-to-optimize--extend)).

---

## Using It

Once installed, you typically just ask the agent in natural language. Under the
hood it runs:

```sh
# 1. Detect — never installs, never edits anything but install-state.json
scripts/check-env.sh

# 2. Preview the plan — no side effects
scripts/bootstrap-macos.sh --dry-run

# 3. Execute — only after the plan matches your confirmed choices
scripts/bootstrap-macos.sh

# 4. Prove completion — fails unless every atom reached a final state
scripts/finalize.sh
```

On Windows substitute `scripts/check-env.ps1`, `scripts/bootstrap-windows.ps1`,
and `scripts/finalize.ps1`.

---

## (c) How to Optimize & Extend

The design is deliberately data-driven, so most customization is editing data,
not code.

1. **Add or remove atoms** by editing
   [`scripts/atoms/catalog.json`](scripts/atoms/catalog.json) (keep the `id`,
   `label`, `required`, `category` schema) and adding the matching row to
   [`references/install-matrix.md`](references/install-matrix.md) and
   [`references/option-catalog.md`](references/option-catalog.md). The catalog
   tests (`tests/catalog.bats`) and reference test enforce that every atom has a
   source and a `command`/`manual-step` shape — so a new atom that forgets its
   source fails fast.

2. **Point install strategies at an internal mirror or pin versions.** The
   `macos_strategy` / `windows_strategy` fields are free text consumed by the
   installer; swap `brew install node` for your org's pinned formula or an
   internal package feed without touching any script logic.

3. **De-hardcode the conformance source.** Today
   [`validate-skill.sh:6`](scripts/lib/validate-skill.sh:6) and
   [`validate-skill.bats:7`](tests/validate-skill.bats:7) default to a path on
   one machine (`/Users/stometa/dev/agent-team/workspace-context.md`). For a
   portable repo, change that default to a checked-in file (e.g.
   `references/constitution.md`) or read it from an env var, so `make test`
   passes on any clone.

4. **Tune the agent baselines.** The generated `CLAUDE.md` / `AGENTS.md` come
   from [`references/baseline-claude.md`](references/baseline-claude.md),
   [`references/baseline-agents.md`](references/baseline-agents.md), and
   [`assets/templates/`](assets/templates). The validator requires the
   anti-fabrication / scope / recommendation-format rules to remain present, so
   extend rather than delete them.

5. **Wire the suite into CI.** `make test` is hermetic (it stubs installers and
   manual-open side effects), making it a clean GitHub Actions gate. Add
   `make coverage` (kcov) to enforce a coverage floor on the shell libraries.

6. **Parallelize installs — carefully.** Installation is sequential today, which
   keeps the audit log linear and readable. Parallelizing would speed up large
   setups but trades away that linear auditability; only do it if you preserve
   per-atom evidence.

7. **Promote the v1 "explain-only" atoms.** `chrome_devtools_mcp`, `crawl4ai_mcp`,
   and `hooks` are intentionally *explained, not installed* in v1. When you are
   ready to actually write MCP config or hooks, add a real install strategy and a
   test that asserts the config is produced.

---

## Recommended Companion Skills

These pair well with this workstation — the first two are even shipped as atoms
in the catalog, so the skill can install them for you.

- **[Superpowers](https://github.com/obra/superpowers)** *(required atom:
  `superpowers`)* — a large library of process skills (brainstorming, TDD,
  systematic debugging, writing plans, dispatching parallel agents…) that upgrade
  how an agent approaches work. This is the backbone skill set most other work
  builds on.

- **[Scientific / Research Agent Skills (K-Dense-AI)](https://github.com/K-Dense-AI/scientific-agent-skills)**
  — skills for scientific and research workflows (literature search, analysis,
  and review). Use these when the workstation is for research-heavy agent tasks.

- **[Academic Research Skills](https://github.com/imbad0202/academic-research-skills)**
  *(optional atom: `academic_research_skills`)* — paper reading, research, and
  review workflows; surfaced as an optional atom in
  [`references/option-catalog.md`](references/option-catalog.md).

---

## (d) References

**This skill's own docs**

- [`SKILL.md`](SKILL.md) — entry point and mandatory workflow
- [`references/install-matrix.md`](references/install-matrix.md) — per-atom
  install strategy, verify command, and official source
- [`references/option-catalog.md`](references/option-catalog.md) — user-facing
  keep/install/decline view
- [`references/prompts.md`](references/prompts.md) — detect & confirm prompt
  templates and the decision→status mapping

**Platform & ecosystem**

- [Agent Skills documentation](https://code.claude.com/docs/en/skills)
- [Claude Code settings & hooks](https://code.claude.com/docs/en/settings)
- [OpenAI Codex CLI](https://github.com/openai/codex) ·
  [Codex CLI docs](https://developers.openai.com/codex/cli)
- [cc-switch (model/provider switching)](https://github.com/farion1231/cc-switch)

**Atom sources** (the canonical install pages, also embedded per-row in the
install matrix): [git](https://git-scm.com/downloads),
[GitHub CLI](https://cli.github.com/manual/installation),
[Node.js](https://nodejs.org/en/download),
[Python](https://www.python.org/downloads/),
[uv](https://docs.astral.sh/uv/getting-started/installation/),
[ripgrep](https://github.com/BurntSushi/ripgrep#installation),
[fd](https://github.com/sharkdp/fd#installation),
[jq](https://jqlang.github.io/jq/download/),
[pandoc](https://pandoc.org/installing.html).

---

## Development & Testing

```sh
make test       # run the full bats suite (41 tests)
make coverage   # run the suite under kcov and enforce a coverage floor
```

- Tests live in [`tests/`](tests) and are hermetic — installers and manual-open
  flows are stubbed, so the suite makes no network calls and installs nothing.
- The shell libraries under `scripts/lib/` are the unit-tested core; the
  top-level scripts are integration-tested through the bootstrap and finalize
  bats files.
- Run `shellcheck scripts/**/*.sh` before sending changes.

> The repository does not ship a license file. Add one before publishing if you
> intend others to reuse it.
