# Verify no reload fires during the kill prompt

Status: ready-for-human

## Problem

- The `[y/N]` kill prompt runs in fzf `execute`, which blocks fzf.
- A reload should therefore not fire while the prompt is open.
- This is not verified.

## Context

- Kill and live refresh: [picker.md](../../../docs/reference/picker.md)

## Acceptance criteria

- [ ] Open the picker. Press `ctrl-x` to show the prompt.
- [ ] Change another agent state while the prompt is open.
- [ ] The prompt and its screen stay unchanged until the user answers.
- [ ] After the answer, the list reloads and shows the change.
- [ ] If a reload fires, record it as a comment and open a fix ticket.

## Comments
