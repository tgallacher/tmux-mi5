# Interrupt (Esc) leaves state working

Status: needs-triage

## Problem

- `Stop` does not fire on a user interrupt.
- State stays `working` until the next hook or until the agent process exits.

## Context

- Gaps: [claude-hooks.md](../../../docs/reference/claude-hooks.md)
- Cleanup: [state-store.md](../../../docs/reference/state-store.md)

Options:
- `PostToolUseFailure` has optional `is_interrupt`. Unverified that it covers a mid-turn Esc.
- Idle timeout.
- Pane check.

## Acceptance criteria

- [ ] Verify with `MI5_DEBUG=1` which events fire on a mid-turn Esc.
- [ ] Pick one option and record the decision as a comment.
- [ ] After an interrupt, the state no longer stays `working`.
- [ ] Add a bats test.

## Comments
