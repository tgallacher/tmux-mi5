# tmux-mi5

A tmux plugin that tracks AI coding agents running in tmux panes. It tells the user when an agent needs input or has finished, and lists all agents in one picker.

## Language

**Agent**:
An AI coding tool that runs in a pane. Claude Code is the only supported agent.
_Avoid_: Bot, assistant, tool

**Pane**:
A tmux pane. Each pane holds at most one agent.
_Avoid_: Terminal, window (a window is a tmux window, a group of panes)

**Session**:
A tmux session. Use this word for nothing else. The state-file key `session` also means the tmux session.
_Avoid_: Conversation, chat, run (see Agent run)

**Agent run**:
One Claude Code conversation. It has a `session_id` and a transcript.
_Avoid_: Session

**State**:
What an agent is doing now: `working`, `needs-input` or `done`.
_Avoid_: Status, phase

**Result**:
The outcome of a `done` state: success, or `error` when the agent reports a failure.
_Avoid_: Error state (there is no separate error state)

**State file**:
The file that records the state of one pane.
_Avoid_: Status file, cache

**Hook**:
A call that an agent makes to mi5 when its state changes. Agents push state through hooks.
_Avoid_: Callback, event handler

**Notification**:
A desktop alert sent when an agent enters `needs-input` or `done`.
_Avoid_: Alert, toast

**Picker**:
The popup list of all agent panes. The user jumps to a pane from it.
_Avoid_: Menu, switcher, dashboard

**Summary**:
The title and PR link of an agent run, shown in the last column of a picker row.
_Avoid_: Description, preview

**Stale state**:
A state file whose pane or agent no longer exists.
_Avoid_: Orphan, dead state

**Old done**:
A picker row with State `done`, Result success, and age at or past `@mi5_done_dim_after` (default 4h). It shows dimmed and stays out of search unless `ctrl-o` includes it.
_Avoid_: Stale (see Stale state), expired
