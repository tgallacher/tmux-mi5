# tmux-mi5

Tracks Claude Code agents in tmux panes.

- Agents push their state through hooks. No pane scraping.
- Sends a desktop notification when an agent needs input or is done.
- An fzf popup lists all agent panes and jumps to one.

## Requirements

- macOS (v1 only)
- tmux 3.2+
- Bash 4+ (`brew install bash`). macOS ships Bash 3.2.
- fzf
- TPM

## Install

Add to `~/.tmux.conf`:

```tmux
# Replace <owner> with the real repository owner.
set -g @plugin '<owner>/tmux-mi5'
```

Then press `prefix + I`.

The plugin installs to `~/.tmux/plugins/tmux-mi5`.

## Agent hook setup

Hooks are not installed for you. Copy them by hand.
The snippet assumes the path `~/.tmux/plugins/tmux-mi5`.

### Claude Code

- Merge `hooks/claude.json` into `~/.claude/settings.json`.
- Keep your existing `hooks` entries. Add these events next to them.
- Events used: `UserPromptSubmit`, `PostToolUse`, `PermissionRequest`,
  `Notification` (matcher `elicitation_dialog`), `Stop`, `StopFailure`,
  `SessionEnd`.

## States

| State | Meaning | Notifies |
|-------|---------|----------|
| `working` | Agent thinks or runs tools. | no |
| `needs-input` | Agent waits for you (question, permission). | yes |
| `done` | Agent finished its turn. | yes |

- A failed turn is `done` with an error marker: `done!`. Claude Code only.
- `done` stays until you send new input. Then the state is `working`.
- Focusing the pane does not clear `done`.
- Notifications fire on a change into `needs-input` or `done`.
- Notifications fire even if the pane has focus.
- No notification while `working`.

## Usage

- `prefix + G` opens the picker.
- Rows sort by state: `needs-input`, then `done`, then `working`.
- `Enter` jumps to the pane.
- `ctrl-x` kills the selected pane. Press `y` at the `[y/N]` prompt to confirm.
- `ctrl-o` includes Old done rows in search (off each time the picker opens). An Old done row is a `done` session (not `done!`) older than `@mi5_done_dim_after`. It shows dimmed and stays out of search results.
- `Esc` closes the picker.
- With no agents, the popup shows `No agents running`. Press any key to close.

## Options

Set in `~/.tmux.conf`. Example: `set -g @mi5_notify off`.

| Option | Default | Purpose |
|--------|---------|---------|
| `@mi5_key_picker` | `G` | Picker key (after prefix). |
| `@mi5_notify` | `on` | Master notification switch. |
| `@mi5_notify_states` | `needs-input,done` | States that notify. |
| `@mi5_input_delay` | `3` | Seconds to wait before a `needs-input` notification. `0` notifies at once. |
| `@mi5_done_dim_after` | `4h` | Age at which a `done` row dims and leaves search. Integer plus `s`, `m`, `h` or `d`. `0` turns it off. |

Reload tmux config after a change to `@mi5_key_picker`.

## Notifications

- Uses `osascript`.
- Notifications show under "Script Editor".
- If a notification shows only in Notification Center with no banner:
  - Open System Settings, Notifications, Script Editor.
  - Set the alert style to Banners or Alerts.
  - Check your Focus modes.

## Troubleshooting

- Set `MI5_DEBUG=1` in the hook command. Example:
  `MI5_DEBUG=1 ~/.tmux/plugins/tmux-mi5/bin/mi5 hook claude Stop`
- Debug mode logs payloads, hook env, stderr and the written state.
- Log file: `~/.local/state/tmux-mi5/debug.log`
  (or `$XDG_STATE_HOME/tmux-mi5/debug.log`).
- State files live in the same directory.

## Known limits

- Interrupt (Esc) in Claude Code leaves the state at `working`.
- Denied permission leaves the state at `needs-input`.
- Cleanup compares the pane command to the agent name.
  npm installs that show `node` are treated as gone.
- Cleanup is lazy. A crashed agent stays listed until the next hook or
  picker open.
- One agent per pane.
- Nested tmux is not supported.
- No notifications when tmux runs on a remote host over SSH.
- macOS only.

## Development

```bash
bats test/
shellcheck -s bash bin/mi5 lib/*.sh mi5.tmux
```

## License

MIT. See `LICENSE`.
