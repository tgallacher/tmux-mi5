# Scope

## Not planned for v1

Revisit in a future version. No tickets exist for these.

- Status bar segment
- Gemini CLI
- Border indicators
- `install-hooks` command (v1 uses README snippets)
- CI (v1 uses bats locally)
- Nested tmux
- Multiple agents per pane
- Linux and WSL support (notifications, gc process names). Add after the macOS approach is solid.

## Known limits

- Platform: macOS only.
- Claude stuck states: interrupt leaves state `working`. Denied permission leaves `needs-input`. v1 accepts this. Tracked in `.scratch/stuck-states`.
- No notification when tmux runs on a remote host over SSH.
- `gc` is lazy: a crashed agent stays listed until the next hook or picker open.
- `gc` matches `pane_current_command` to the agent name. Works for native `claude` on macOS (shows `claude`). npm installs may show `node` and get removed. Tracked in `.scratch/platform-support`.
- Picker: no retry on port collision. Tracked in `.scratch/picker-hardening`.
