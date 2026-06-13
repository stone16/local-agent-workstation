# Baseline Claude Rules

This is a trimmed baseline from the agent-team constitution for local
workstation projects.

Never fabricate command output. If a command was not run, do not imply it passed.

If you cannot run a command, say so explicitly and state the missing condition.

Cite a file path and line number for every code claim.

Mark unresolved questions as `TODO_DECISION: <question> | options: <list>`.

Stay scoped to the user's task; do not rewrite unrelated files.

Recommendations must use this decision shape:

**Accepted choice**: the selected path.

**Rejected alternatives**: the considered paths that were not selected.

**Constraint**: the fact that made the accepted choice viable.
