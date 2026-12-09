# Denied permission leaves needs-input

Status: needs-triage

## Problem

- The user denies a permission prompt. No event fires.
- State stays `needs-input` until the next `PostToolUse`, `Stop` or `UserPromptSubmit`.

## Context

- Gaps: [claude-hooks.md](../../../docs/reference/claude-hooks.md)
- Same option family as ticket 01: `PostToolUseFailure`, idle timeout, pane check.

## Acceptance criteria

- [ ] Verify with `MI5_DEBUG=1` that no event fires on denial.
- [ ] Pick an option and record the decision as a comment.
- [ ] After a denial, the state no longer stays `needs-input`.
- [ ] Add a bats test.

## Comments
