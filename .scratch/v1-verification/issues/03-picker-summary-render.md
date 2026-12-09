# Verify picker row summary in a live popup

Status: ready-for-human

## Problem

- Row summary code is done. The manual exit check is not done.
- Bats tests cover title priority, title only, PR only, both, the 320-character cut and each fallback.

## Context

- Summary rules: [picker.md](../../../docs/reference/picker.md)
- Transcript entries: [claude-hooks.md](../../../docs/reference/claude-hooks.md)

## Acceptance criteria

- [ ] In a live popup, the title renders bold and the PR link renders cyan (needs `--ansi`).
- [ ] Row shows the title of a live Claude Code agent run.
- [ ] Run `/rename` in the agent. The picker shows the new title on the next open or reload.
- [ ] Columns stay aligned.

## Comments
