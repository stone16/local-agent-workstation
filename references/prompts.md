# Bootstrap Prompt Templates

## Detect prompt

Check my local environment first. Do not install anything and do not modify files outside `install-state.json`.

Report:

- installed versions
- missing items
- suggested install order
- platform and architecture detected by the script

## Confirm prompt

For each atom, show the detected version and recommendation before any action.

Required atom example:

```text
Detected Node.js v22.12.0.
Recommendation: keep current version unless you explicitly want the LTS installer.
Choose: keep / upgrade / skip
```

Optional atom example:

```text
Academic Research Skills supports paper reading, research, and review workflows.
Recommendation: useful, but not required for the base workstation.
Choose: install / decline / decide later
```

## Decision mapping

| Decision | Status |
|---|---|
| keep | already-present |
| install | installed or failed |
| decline | declined |
| later | decide-later |
| manual-step | explained |
| explain | explained |
