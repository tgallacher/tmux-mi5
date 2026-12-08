# tmux-mi5 Spec

> Living document. Status: DRAFT. Last updated: 2026-12-07.


## 1. Repo structure

```
tmux-mi5/
├── mi5.tmux              # TPM entry point. Binds keys, reads @mi5_* options
├── bin/
│   └── mi5               # CLI dispatcher (bash). Subcommands: hook, picker, gc
├── lib/
│   ├── options.sh        # Read @mi5_* options with defaults
│   ├── state.sh          # Read/write/clean per-pane state files
│   ├── notify.sh         # OSC 777 notification to client ttys
│   └── picker.sh         # fzf picker
├── hooks/                # Copy-paste agent config snippets
│   ├── claude.json
│   └── codex.toml
├── test/                 # bats tests
├── LICENSE               # MIT
├── SPEC.md
└── README.md
```

- `mi5.tmux` stays thin: set bindings, call `bin/mi5`.
- One executable (`bin/mi5`), sourced libs. Hooks call `mi5 hook ...`.

## 2. Summary

A Tmux plugin to simplify and manage agents working on awesome stuff.

- tmux plugin (TPM), pure Bash 4+.
- Monitors AI coding agents in tmux panes and across sessions: Claude Code, Codex.
- Agents push state through their hooks. No pane scraping.
- Notifies the user only when an agent needs input or has finished (including failure). No notifications while working.
- fzf popup lists agent panes and jumps to one.
- Platform (v1): macOS only. Linux and WSL deferred until the macOS approach is solid. tmux 3.2+. License: MIT.

### Decisions

| Area | Decision |
|------|----------|
| Form | TPM plugin |
| Language | Bash 4+ (`#!/usr/bin/env bash`). macOS users need Homebrew bash |
| Bash check | `mi5.tmux` and `bin/mi5` check `BASH_VERSINFO[0] >= 4` at start. If lower: `tmux display-message` and stderr print `tmux-mi5 needs Bash 4+ (found X). On macOS: brew install bash`; exit 1 |
| tmux | 3.2+ (`display-popup`) |
| License | MIT |
| Platforms | macOS only (v1). Linux, WSL deferred |
| Agents (v1) | Claude Code, Codex. Gemini CLI deferred |
| Detection | Hooks, agent-pushed |
| Agents per pane | 1. State file is keyed by pane id; a later hook from another agent overwrites it |
| States | `working`, `needs-input`, `done` (see 3.1) |
| State store | Files in `${XDG_STATE_HOME:-~/.local/state}/tmux-mi5/` |
| UI surfaces | fzf popup picker, desktop notifications |
| Notifications | macOS only. OSC 777 escape written to attached client ttys (see 3.4). Always notify, even if pane focused |
| Picker | Requires fzf. Default key `prefix + g`. Design under discussion |
| Hook setup | README snippets only |
| Tests | bats. CI deferred |
| Naming | "mi5" is only a name. No theming |
| Nested tmux | Not supported |
| Not in v1 | Status bar segment (deferred), border indicators, Gemini CLI, `install-hooks`, CI |

## 3. Feature deep dive

### 3.1 States and transitions

| State | Meaning | Notifies |
|-------|---------|----------|
| `working` | Agent is thinking or running tools | no |
| `needs-input` | Agent waits for user (question, permission) | yes |
| `done` | Agent finished its turn, success or failure | yes |

- Failure is a `done` with `result=error` when the agent reports it. No separate `error` state. (Changed from earlier draft: user wants notification on failure only as a final outcome.)
- `working` to `needs-input`: agent asks for input.
- `needs-input` to `working`: agent is no longer prompting for input (user answered, agent continues).
- `working` to `done`: agent finishes.
- `done` stays until the user sends new input and the agent starts work again, then `working`. `done` does not clear on pane focus or by timeout.
- Pane gone or agent process gone: state file deleted (see 3.5).

### 3.2 Hook ingestion

- CLI: `mi5 hook <agent> <event>`; reads agent payload from stdin where provided.
- Pane from `$TMUX_PANE`. No-op outside tmux.
- Always exit 0. A hook must never break the agent.
- Event mapping (to confirm by research):

| State | Claude Code | Codex |
|-------|-------------|-------|
| working | `UserPromptSubmit`, `PostToolUse` | `UserPromptSubmit`, `PreToolUse`, `PostToolUse` hooks |
| needs-input | `PermissionRequest`, `Notification` (`elicitation_dialog`) | `PermissionRequest` hook |
| done | `Stop` | `Stop` hook (stdin JSON). `notify` (argv) is the alternative |
| done (error) | `StopFailure` (`error`: rate_limit, authentication_failed, server_error, ...) | none documented. `PostModelRequest` has `status`/`error`, values undocumented |
| cleared | `SessionEnd` (1.5 s default budget) + process check | `SessionEnd` hook (1 s timeout, `reason` always `other`) + process check |

Claude Code research (docs read 2026-12-07 at code.claude.com/docs/en/hooks; `PermissionRequest`/`PreToolUse` sections came from fetch summaries):
- Hooks: `~/.claude/settings.json` (also project and local settings, plugins). Command hooks get JSON on stdin with `session_id`, `cwd`, `hook_event_name`.
- `PermissionRequest` fires when a tool call needs approval, immediately. `Notification` with `notification_type=permission_prompt` fires only after about 6 s idle. Use `PermissionRequest`.
- `Notification` `idle_prompt` fires about 60 s after the turn finished. Ignore it: state is already `done`.
- `StopFailure` fires instead of `Stop` on API error. Gives `result=error` with an `error` code.
- No event reports the user's permission answer. After approval, `PostToolUse` flips to `working`.
- Gap: `Stop` does not fire on user interrupt. State stays `working`. `PostToolUseFailure` has optional `is_interrupt`. Unverified if it covers a mid-turn Esc.
- Gap: user denying a permission prompt has no event. State stays `needs-input` until the next `PostToolUse`, `Stop` or `UserPromptSubmit`.
- `SessionEnd` `reason`: clear, resume, logout, prompt_input_exit, other. Ctrl-C behaviour undocumented. Process check covers it.

Codex research (docs read 2026-12-07, summarised by a small model; re-verify field names before coding):
- Codex has a Claude-style hooks system: `hooks.json` or `[[hooks.<Event>]]` in `~/.codex/config.toml`; JSON on stdin; events include `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`, `PostToolUse`, `PostModelRequest`, `Stop`, `Interrupt`.
- `notify` fires only `agent-turn-complete`, JSON as last argv argument. Not used; hooks cover it with one mechanism.
- No event for "approval answered". Use `PostToolUse` or `UserPromptSubmit` to flip `needs-input` to `working`.
- No documented failure event. `Stop` has no error field. Error detection for Codex is a gap.
- `Interrupt` hook fires on user interrupt: candidate for `done`.
- Docs: developers.openai.com/codex/hooks (redirects to learn.chatgpt.com/docs/hooks).

### 3.3 State store

- One file per pane: `<state_dir>/<server_pid>-<pane_number>` (pane id without `%`, e.g. `%17` on server pid 4242 is `4242-17`). Pane ids reset on server restart; server pid disambiguates.
- Content `key=value`: `state`, `result`, `error` (error code or empty), `agent`, `updated` (epoch seconds; shown to the user as ISO 8601 UTC), `session`, `window`, `cwd`.
- Atomic write: temp file then `mv`.
- Internal interface (between libs):
  - `mi5_state_list`: TSV `pane_id state result agent updated cwd`, current server only.
  - `mi5_gc`: delete stale files.
  - `mi5_option <name> <default>`: read `@mi5_<name>`.
  - `mi5_notify <title> <body>`: always returns 0, never blocks.
  - `mi5_picker [--list|--preview <pane>|--kill <pane>]`.
  - `bin/mi5` exports `MI5_ROOT`, `MI5_BIN` and sources `lib/*.sh`.
- Reading all state: glob the directory. No tmux calls needed except for liveness check.

### 3.4 Desktop notifications

- Fire on transition into `needs-input` and `done`.
- Title: agent + session:window. Body: state (and result if error).
- Platform: macOS only (v1).
- Backend (decided 2026-12-08): OSC 777 terminal escape, written straight to each attached tmux client tty.
  - Sequence: `ESC ] 777 ; notify ; <title> ; <body> BEL`.
  - Targets: every tty from `tmux list-clients -F '#{client_tty}'`. No clients attached: nothing sent.
  - No `allow-passthrough` needed (keeps tmux 3.2 minimum). No OS tool. Works over SSH.
  - Sanitise: strip control characters (ESC, BEL, newlines) from title and body; replace `;` in the title.
  - Requires a terminal with OSC 777 support. v1 target: Ghostty.
  - Not used: `osascript`, `terminal-notifier` (unmaintained), OS-specific Linux/WSL tools.
- Evidence (2026-12-08, macOS, Ghostty 1.4.0, tmux 3.7b):

| Candidate | Result |
|-----------|--------|
| `osascript` | Delivered to Notification Center; banner hidden by macOS settings |
| OSC 777 to client tty | Delivered to Notification Center; banner hidden by macOS settings |
| OSC 9 to client tty | Delivered to Notification Center; banner hidden by macOS settings |
| `terminal-notifier` | Rejected: unmaintained |

- User setup note (README): if notifications land in Notification Center but no banner shows, set System Settings → Notifications → Ghostty → alert style to Banners or Alerts, and check Focus modes.

### 3.5 Cleanup (stale state)

Runs on every hook call and picker open (`mi5 gc`):
- Delete file if pane id not in `tmux list-panes -a -F '#{pane_id}'`.
- Delete file if server pid differs from current.
- Delete file if pane's `#{pane_current_command}` no longer matches the agent (agent exited with no final hook, crash, Ctrl-C).
- Known gap: cleanup is lazy. A crashed agent stays listed until the next hook or picker open.

### 3.6 Popup picker

Decided:
- `prefix + g` opens `tmux display-popup` running fzf. Always opens, even with zero or one agent.
- Scope: all agent panes, all sessions. No scope toggle.
- Row: state, agent, session:window.pane, cwd, age.
- Preview: metadata only (state, result, agent, cwd, `updated` timestamp). No `capture-pane`.
- Enter: jump (`switch-client`, `select-window`, `select-pane`).
- Kill pane: `ctrl-x`, active only inside the picker. Asks `Kill <session:window.pane>? [y/N]` first (fzf header prompt). Only `y` kills; then list reloads.
- Empty list: popup shows `No agents running` and closes on any key.
- Sort: `needs-input`, then `done`, then `working`.
- Not included: clear-state action, quick reply, scope toggle.

### 3.7 Configuration (tmux options)

| Option | Default | Purpose |
|--------|---------|---------|
| `@mi5_key_picker` | `g` | Picker key (after prefix) |
| `@mi5_notify` | `on` | Master notification switch |
| `@mi5_notify_states` | `needs-input,done` | States that notify |

### 3.8 Hook installation

- v1: README snippets from `hooks/`. User pastes into agent config.

## 4. Build plan

Approach: build in slices, riskiest first. Each slice ends with one check. Update this spec at the end of each slice with facts found (especially hook payloads).

| # | Slice | Scope | Exit check |
|---|-------|-------|------------|
| 1 | Hook to state file | `bin/mi5 hook`, `lib/state.sh`, Bash 4+ check. Wire real Claude Code and Codex hooks; log raw payloads | State file shows correct `working`, `needs-input`, `done` transitions in a real session. Section 3.2 corrected against logged payloads |
| 2 | Cleanup | `mi5 gc`: pane gone, agent process gone, server pid changed | bats test for each case. Manual: kill a live agent, state file removed on next hook or picker open |
| 3 | Notifications | `lib/notify.sh`: macOS backend. Fire on `needs-input` and `done` | User sees a real notification on macOS |
| 4 | Picker | `lib/picker.sh`: fzf list, sort, metadata preview, jump, `ctrl-x` kill with `[y/N]`, empty state | Manual run with two agents in different sessions |
| 5 | TPM entry and docs | `mi5.tmux`, `lib/options.sh`, `@mi5_*` options, README, `hooks/` snippets, LICENSE | Fresh TPM install works from README alone |

Status (2026-12-08):
- Slices 1-4 code written. `bats test/`: 34/34 pass (bats 1.14.0, macOS). shellcheck clean on `bin/mi5`, `lib/*.sh`.
- Slice 1 exit check NOT done: no live run with real Claude Code hooks yet. Codex not installed; Codex path unverified.
- Slice 3: REOPENED. Backend decided: OSC 777 to client ttys (3.4). `lib/notify.sh` to be rewritten; old osascript/Linux/WSL code removed.
- Slice 4: interactive fzf UI, Enter jump, `display-popup` not run manually.
- Slice 5: not started.
- Known limit: gc matches `pane_current_command` to agent name. Works for native `claude` on macOS (shows `claude`). npm installs may show `node` and get removed.

## 5. Out of scope for v1 (revisit in a future version)

1. Claude stuck states: interrupt leaves state at `working`; denied permission leaves `needs-input`. v1 accepts this. Options later: idle timeout, pane check.
2. Codex error signal: none documented. v1 has no `result=error` for Codex. Option later: derive from `PostModelRequest.error`.
3. Codex `Interrupt` hook mapping. v1 does not use it.
4. Status bar segment.
5. Gemini CLI, border indicators, `install-hooks`, CI, nested tmux, multiple agents per pane.
6. Linux and WSL support (notifications, gc process names). Add after the macOS approach is solid.

## 6. Open questions

None blocking v1.
