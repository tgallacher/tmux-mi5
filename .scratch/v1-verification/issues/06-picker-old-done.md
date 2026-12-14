# Verify picker Old done rows

Status: ready-for-human

## Problem

- Old done dimming and the search rule have tests for the row output and the fzf match. The interactive behaviour is not tested.

## Context

- Spec: [picker-dim-old-done](../../picker-dim-old-done/spec.md)
- Reference: [picker.md](../../../docs/reference/picker.md)

## Acceptance criteria

- [ ] Open the picker with `done` rows at 3h and 5h (success result).
- [ ] The 5h row is dimmed. The 3h row is not.
- [ ] Type a query that matches both rows. The 5h row disappears.
- [ ] Press `ctrl-o`. The 5h row returns. The header ends with `: on`.
- [ ] Press `ctrl-o` again. The 5h row disappears. The header ends with `: off`.
- [ ] Reopen the picker. The toggle is off.
- [ ] Enter on a dimmed row jumps. `ctrl-x` on a dimmed row kills.
- [ ] A row crosses the threshold while the picker is open: it dims within about 1 s.

## Comments
