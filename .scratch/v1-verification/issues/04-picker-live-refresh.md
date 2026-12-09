# Verify picker live refresh

Status: ready-for-human

## Problem

- Live refresh code is done. `bats test/` passed 45/45 on 2026-12-08. The manual exit check is not done.

## Context

- Mechanism: [picker.md](../../../docs/reference/picker.md)

## Acceptance criteria

- [ ] Open the picker. Change an agent state (for example answer a permission prompt).
- [ ] The row state updates with no keypress.
- [ ] The cursor stays on the same pane when rows re-sort.
- [ ] No flash or blank list during reload.
- [ ] After the picker closes, the refresh loop process is gone (check with `ps`).

## Comments
