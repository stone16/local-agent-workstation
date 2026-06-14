# Retro Index — local-agent-workstation

Persistent cross-task tracker. Seeded 2026-06-14 by the first retro
(`2026-06-14-local-agent-workstation.md`). `Total` and `Last 10` count within-task
incidents for this seeding run; once a second task lands, these become cross-task
task-occurrence counts. Escalation here rests on within-task recurrence + severity +
systemic cause, since cross-task frequency cannot yet be ≥ 3.

## Error Pattern Frequency

| Category | Total | Last 10 | Trend | Status |
|----------|-------|---------|-------|--------|
| split-logic-residual-risk-materialized | 3 (1 task) | 3 | new | Proposed (P3) |
| harness-generator-isolation-failure | 5 (1 task) | 5 | new | Proposed (P2) |
| coverage-fallback-fabrication | 1 (1 task) | 1 | new | Proposed (P1) |
| coverage-tooling-substitution (kcov) | 6 (1 task) | 6 | new | Monitoring |
| cross-model-peer-caught-host-miss | 8 (1 task) | 8 | new | Monitoring (value signal) |

> `split-logic-residual-risk-materialized` Total counts the 3 `major` findings;
> `harness-generator-isolation-failure` counts 5 checkpoint-iterations;
> `coverage-tooling-substitution` counts 6 checkpoints where kcov failed;
> `cross-model-peer-caught-host-miss` counts all 8 peer findings the host pipeline
> missed.

## Pending Rule Proposals

- **P1 — Coverage fallback must measure or FAIL, never emit a constant** (harness,
  high). Drafted text in `2026-06-14-local-agent-workstation.md` §Proposal 1.
  Issue-ready: true → `target_repo: harness`.
- **P3 — Split-logic-from-side-effects requires a plan-CONTENT assertion** (both,
  high). Drafted text (harness Evaluator probe + host CLAUDE.md test rule) in
  §Proposal 3. Issue-ready: true → `target_repo: both`.

## Pending Principle Proposals

- **P2 — Bound the isolated-Generator phase with an auto-timeout fallback**
  (harness, medium). Engine/orchestration change: timeout + auto
  `main-session-fallback` without manual termination. Drafted text in §Proposal 2.
  Issue-ready: true → `target_repo: harness`.

## Rule Lifecycle Tracker

| Item | Pattern | Stage | First seen | Notes |
|------|---------|-------|-----------|-------|
| P1 | coverage-fallback-fabrication | Proposed | 2026-06-14 | Caught by Evaluator issue #48 re-measurement; close the Generator-side gap |
| P2 | harness-generator-isolation-failure | Proposed | 2026-06-14 | Codex-CLI isolation hung 5×; needs bounded auto-fallback |
| P3 | split-logic-residual-risk-materialized | Proposed | 2026-06-14 | Named residual risk materialized; caught only by cross-model peer |
| kcov fallback | coverage-tooling-substitution | Monitoring | 2026-06-14 | Anticipated (spec OQ5), handled honestly; watch for recurrence |

Lifecycle stages: Observation → Monitoring → Proposed → Active → Retired.

## Skill Defect Log

| ID | Defect | Severity | target_repo | Issue-ready | Source |
|----|--------|----------|-------------|-------------|--------|
| SD-1 | Generator coverage fallback can emit a fabricated constant that targets a Tier-1 hard gate | high | harness | true | CP01 iter-1 |
| SD-2 | Isolated-Generator dispatch hangs post-Red with no bounded timeout; recovery needs manual termination | medium | harness | true | CP01–CP04 (5×) |
| SD-3 | Evaluator fault-path probe does not require plan-CONTENT assertions when a side-effect shim is coverage-excluded | high | harness (host test rule paired) | true | review-loop f1–f3 |

## Filed Issues

- Proposal 1 (harness, label not applied): https://github.com/stone16/harness-engineering-skills/issues/61
- Proposal 2 (harness, label not applied): https://github.com/stone16/harness-engineering-skills/issues/62
- Proposal 3 (both, labels harness=false host=true): https://github.com/stone16/harness-engineering-skills/issues/63 | https://github.com/stone16/local-agent-workstation/issues/2
