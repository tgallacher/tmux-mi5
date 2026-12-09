# gc may remove panes that show node instead of claude

Status: needs-triage

## Problem

- `mi5 gc` deletes a state file when `#{pane_current_command}` no longer matches the agent name.
- Native `claude` on macOS shows `claude`. It works.
- npm installs may show `node`. gc may then delete live agent state.

## Context

- Cleanup rules: [state-store.md](../../../docs/reference/state-store.md)
- Limits: [scope.md](../../../docs/reference/scope.md)

## Acceptance criteria

- [ ] Check what `pane_current_command` shows for an npm install of Claude Code.
- [ ] If it shows `node`, change the match so live agents are kept.
- [ ] Agents that exited are still cleaned up.
- [ ] bats test for each case.

## Comments
