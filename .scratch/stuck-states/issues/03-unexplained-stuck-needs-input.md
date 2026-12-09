# Unexplained stuck needs-input after PostToolUse and Stop

Status: needs-triage

## Problem

- In an earlier run (12:48-12:49 UTC, 2026-12-08) `PostToolUse` and `Stop` were logged for pane `%116`.
- The state file stayed `needs-input`.
- Not reproduced. Errors were discarded in that run.

## Context

- Live verification: [claude-hooks.md](../../../docs/reference/claude-hooks.md)
- Debug mode now logs hook env, stderr and the written state.

## Acceptance criteria

- [ ] Reproduce with `MI5_DEBUG=1`.
- [ ] Record the cause from the debug log as a comment.
- [ ] Fix the cause, or close as not reproducible after repeated tries.
- [ ] Add a bats test if the cause is in mi5.

## Comments
