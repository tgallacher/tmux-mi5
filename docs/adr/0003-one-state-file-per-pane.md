# One state file per pane, keyed by server pid and pane number

State lives in `${XDG_STATE_HOME:-~/.local/state}/tmux-mi5/<server_pid>-<pane_number>`. One file per pane means writers never contend over a shared file. A reader globs the directory. Pane ids reset when the tmux server restarts, so the server pid in the key tells old files from new ones.

## Consequences

- One agent per pane. A later hook from another agent overwrites the file.
- Writes are atomic: temp file, then `mv`.
- Files from old servers are stale and `mi5 gc` deletes them.
