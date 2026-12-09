# Desktop notifications

- Fire on a transition into `needs-input` and `done`.
- Title: agent + session:window. Body: state (and result if error).
- Platform: macOS only.
- Always notify, even if the pane is focused.

## Backend

Decided 2026-12-08. See ADR 0004 for the reasons and the evidence table.

`osascript -e 'display notification "<body>" with title "<title>"'`

- Built into macOS. No dependency. Works from inside tmux. Terminal-independent.
- Notifications show under "Script Editor" in Notification Center.
- Escape `\` and `"` in title and body for the AppleScript string literal. Strip control characters. No `eval`.
- Run detached in the background. Never block or fail the hook.

## Not used

- OSC 777/9 terminal escapes: not shown in Ghostty.
- `terminal-notifier`: unmaintained.

## User setup note (README)

If notifications land in Notification Center but no banner shows:
- Set System Settings, Notifications, Script Editor, alert style to Banners or Alerts.
- Check Focus modes.

## Limits

- No notification when tmux runs on a remote host over SSH.
- `needs-input` notifies after `@mi5_input_delay` seconds (default 3), and only if the state is unchanged. This hides the spurious notification from Claude auto mode (see [claude-hooks.md](claude-hooks.md)). Real prompts notify late by the delay.
- Two `needs-input` writes inside one second (`needs-input`, `working`, `needs-input`) can notify twice: `updated` has 1 s resolution.
