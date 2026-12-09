# Verify picker popup run, jump and kill

Status: ready-for-human

## Problem

- Picker code is done. The interactive fzf UI and Enter jump were not run through `display-popup` by hand.

## Context

- Picker: [picker.md](../../../docs/reference/picker.md)

## Acceptance criteria

- [ ] Start two agents in different tmux sessions.
- [ ] `prefix + g` opens the picker through `display-popup`. Both agents are listed.
- [ ] Enter jumps to the chosen pane (`switch-client`, `select-window`, `select-pane`).
- [ ] `ctrl-x` asks `Kill <session:window.pane>? [y/N]`.
- [ ] Any key except `y` keeps the pane. `y` kills it and the list reloads.

## Comments
