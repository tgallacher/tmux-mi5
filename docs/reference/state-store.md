# State store

## File format

- One file per pane: `<state_dir>/<server_pid>-<pane_number>`. Pane number is the pane id without `%`. Example: `%17` on server pid 4242 is `4242-17`. See ADR 0003.
- `state_dir` is `${XDG_STATE_HOME:-~/.local/state}/tmux-mi5/`.
- Content is `key=value`:
  - `state`
  - `result`
  - `error` (error code or empty)
  - `agent`
  - `updated` (epoch seconds; shown to the user as ISO 8601 UTC)
  - `session` (tmux session)
  - `window`
  - `cwd`
  - `transcript` (agent transcript path from hook stdin `transcript_path`; empty if not given)
- Atomic write: temp file, then `mv`.
- Read all state: glob the directory. No tmux calls are needed except for the liveness check.

## Internal interface (between libs)

- `mi5_state_list`: TSV `pane_id state result agent updated cwd transcript`. Current server only.
- `mi5_gc`: delete stale files.
- `mi5_option <name> <default>`: read `@mi5_<name>`.
- `mi5_notify <title> <body>`: always returns 0, never blocks.
- `mi5_picker [--list|--kill <pane>]`.
- `bin/mi5` exports `MI5_ROOT`, `MI5_BIN` and sources `lib/*.sh`.

## Cleanup (stale state)

`mi5 gc` runs on every hook call and picker open. It deletes a file when:
- the pane id is not in `tmux list-panes -a -F '#{pane_id}'`.
- the server pid differs from the current one.
- the pane's `#{pane_current_command}` no longer matches the agent (agent exited with no final hook, crash, Ctrl-C).

Known gaps:
- Cleanup is lazy. A crashed agent stays listed until the next hook or picker open.
- `pane_current_command` matching can remove live panes. See `.scratch/platform-support`.
