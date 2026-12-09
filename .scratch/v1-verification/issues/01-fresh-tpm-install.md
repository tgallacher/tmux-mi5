# Verify fresh TPM install from README alone

Status: ready-for-human

## Problem

- Code for `mi5.tmux`, `README.md` and `LICENSE` is done. Binding was verified on an isolated tmux server (2026-12-08).
- The exit check is not done: a fresh TPM install by the user, following only the README.
- `README.md` has the placeholder `<owner>/tmux-mi5`.

## Context

- Overview: [overview.md](../../../docs/reference/overview.md)
- Config: [config.md](../../../docs/reference/config.md)

## Acceptance criteria

- [ ] Replace `<owner>/tmux-mi5` in `README.md` with the real repo path.
- [ ] On a clean tmux config, add the plugin line from the README and install with TPM.
- [ ] `prefix + g` opens the picker.
- [ ] Hook snippets from the README work with no other steps.
- [ ] Note any missing README step as a comment here.

## Comments
