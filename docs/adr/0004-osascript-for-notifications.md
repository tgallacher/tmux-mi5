# osascript for notifications

mi5 sends desktop notifications with `osascript -e 'display notification ...'`. It is built into macOS, needs no dependency, works from inside tmux and does not depend on the terminal. Notifications show under "Script Editor" in Notification Center.

## Considered Options

- OSC 777 / OSC 9 terminal escapes: rejected. Ghostty did not show them in any test.
- `terminal-notifier`: rejected. It is unmaintained.
- `launchctl asuser <uid> osascript`: works, but not needed.

Evidence (2026-12-08, macOS, Ghostty 1.4.0, tmux 3.7b):

| Candidate | Result |
|-----------|--------|
| `osascript` from inside tmux | WORKS: shown in Notification Center under Script Editor (13:13 UTC test, after user adjusted notification settings) |
| `launchctl asuser <uid> osascript` | WORKS: same as above; not needed |
| OSC 777 to client tty | NOT shown (several tests, incl. 13:15:48 UTC with Ghostty unfocused the whole time). One brief unidentified Ghostty banner seen once; not reproducible |
| OSC 777 / OSC 9 to pane tty, plain and tmux-passthrough wrapped | NOT shown |
| `terminal-notifier` | Rejected: unmaintained |

Earlier "delivered" entries were misread: they came from another tool (Rex) via `osascript`, not from mi5 tests.

## Consequences

- macOS only (see `docs/reference/scope.md`).
- No notification when tmux runs on a remote host over SSH.
