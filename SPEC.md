# tmux-mi5 Spec

> Living document. Status: DRAFT. Last updated: 2026-12-08.


## 1. Repo structure

```
tmux-mi5/
├── mi5.tmux              # TPM entry point. Binds keys, reads @mi5_* options
├── bin/
│   └── mi5               # CLI dispatcher (bash). Subcommands: hook, picker, gc
├── lib/
│   ├── options.sh        # Read @mi5_* options with defaults
│   ├── state.sh          # Read/write/clean per-pane state files
│   ├── notify.sh         # osascript notification
│   └── picker.sh         # fzf picker
├── hooks/                # Copy-paste agent config snippets
│   └── claude.json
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
- Monitors AI coding agents in tmux panes and across sessions: Claude Code.
- Agents push state through their hooks. No pane scraping.
- Notifies the user only when an agent needs input or has finished (including failure). No notifications while working.
- fzf popup lists agent panes and jumps to one.
- Platform (v1): macOS only. Linux and WSL deferred until the macOS approach is solid. tmux 3.2+. License: MIT.

### Decisions

| Area | Decision |
|------|----------|
| Form | TPM plugin |
| Language | Bash 4+ (`#!/usr/bin/env bash`). macOS users need Homebrew bash |
| Bash check | `mi5.tmux` and `bin/mi5` check `BASH_VERSINFO[0] >= 4` at start. If lower: message `tmux-mi5 needs Bash 4+ (found X). On macOS: brew install bash`; exit 1. `bin/mi5` prints it to stderr and (inside tmux) `tmux display-message`; `mi5.tmux` uses `tmux display-message` only |
| tmux | 3.2+ (`display-popup`) |
| License | MIT |
| Platforms | macOS only (v1). Linux, WSL deferred |
| Agents (v1) | Claude Code only. Gemini CLI deferred |
| Detection | Hooks, agent-pushed |
| Agents per pane | 1. State file is keyed by pane id; a later hook from another agent overwrites it |
| States | `working`, `needs-input`, `done` (see 3.1) |
| State store | Files in `${XDG_STATE_HOME:-~/.local/state}/tmux-mi5/` |
| UI surfaces | fzf popup picker, desktop notifications |
| Notifications | macOS only. `osascript` (see 3.4). Always notify, even if pane focused |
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
- Event mapping (Claude Code):

| State | Claude Code event |
|-------|-------------------|
| working | `UserPromptSubmit`, `PostToolUse` |
| needs-input | `PermissionRequest`, `Notification` (`elicitation_dialog`) |
| done | `Stop` |
| done (error) | `StopFailure` (`error`: rate_limit, authentication_failed, server_error, ...) |
| cleared | `SessionEnd` (1.5 s default budget) + process check |

Claude Code live verification (2026-12-08, Claude Code 2.1.337, `MI5_DEBUG=1`):
- Full cycle confirmed in pane `%116`: `UserPromptSubmit` (working), `PermissionRequest` (needs-input, notification sent), `PostToolUse` (working), `Stop` (done, notification sent), `SessionEnd` (state file deleted, `reason=prompt_input_exit`).
- AskUserQuestion fires `PermissionRequest` with `tool_name=AskUserQuestion`. Already mapped to needs-input; no extra event needed.
- `Notification` `permission_prompt` fires about 6 s after `PermissionRequest`; ignored as intended.
- `Notification` `idle_prompt` fires about 60 s after `Stop`; ignored as intended.
- Unexplained, not reproduced: in an earlier run (12:48-12:49 UTC) `PostToolUse` and `Stop` were logged for `%116` but the state file stayed `needs-input`. Errors were discarded then. Debug mode now logs hook env, stderr and the written state, so a repeat will show the cause.

Claude Code research (docs read 2026-12-07 at code.claude.com/docs/en/hooks; `PermissionRequest`/`PreToolUse` sections came from fetch summaries):
- Hooks: `~/.claude/settings.json` (also project and local settings, plugins). Command hooks get JSON on stdin with `session_id`, `cwd`, `hook_event_name`.
- `PermissionRequest` fires when a tool call needs approval, immediately. `Notification` with `notification_type=permission_prompt` fires only after about 6 s idle. Use `PermissionRequest`.
- `Notification` `idle_prompt` fires about 60 s after the turn finished. Ignore it: state is already `done`.
- `StopFailure` fires instead of `Stop` on API error. Gives `result=error` with an `error` code.
- No event reports the user's permission answer. After approval, `PostToolUse` flips to `working`.
- Gap: `Stop` does not fire on user interrupt. State stays `working`. `PostToolUseFailure` has optional `is_interrupt`. Unverified if it covers a mid-turn Esc.
- Gap: user denying a permission prompt has no event. State stays `needs-input` until the next `PostToolUse`, `Stop` or `UserPromptSubmit`.
- `SessionEnd` `reason`: clear, resume, logout, prompt_input_exit, other. Ctrl-C behaviour undocumented. Process check covers it.
- Hook stdin also has `transcript_path` (per docs; not yet seen in mi5 debug logs). Path: `~/.claude/projects/<encoded-cwd>/<session_id>.jsonl`.

Claude Code transcript entries (local check 2026-12-08, 30 most recent transcripts; format is internal and undocumented, may change):

| `type` | Fields | Notes |
|--------|--------|-------|
| `pr-link` | `prUrl`, `prNumber`, `prRepository`, `timestamp` | Written when the session links a PR |
| `custom-title` | `customTitle` | Set by `/rename` |
| `ai-title` | `aiTitle` | Generated title |
| `agent-name` | `agentName` | Same value as `customTitle` in samples. Not used |
| `last-prompt` | `lastPrompt` | Last user prompt. Not used |

- Entries repeat (one file had 69 `ai-title` lines). Last entry of a type wins.
- No `type: summary` entry seen.

### 3.3 State store

- One file per pane: `<state_dir>/<server_pid>-<pane_number>` (pane id without `%`, e.g. `%17` on server pid 4242 is `4242-17`). Pane ids reset on server restart; server pid disambiguates.
- Content `key=value`: `state`, `result`, `error` (error code or empty), `agent`, `updated` (epoch seconds; shown to the user as ISO 8601 UTC), `session`, `window`, `cwd`, `transcript` (agent transcript path from hook stdin `transcript_path`; empty if not given).
- Atomic write: temp file then `mv`.
- Internal interface (between libs):
  - `mi5_state_list`: TSV `pane_id state result agent updated cwd`, current server only.
  - `mi5_gc`: delete stale files.
  - `mi5_option <name> <default>`: read `@mi5_<name>`.
  - `mi5_notify <title> <body>`: always returns 0, never blocks.
  - `mi5_picker [--list|--kill <pane>]`.
  - `bin/mi5` exports `MI5_ROOT`, `MI5_BIN` and sources `lib/*.sh`.
- Reading all state: glob the directory. No tmux calls needed except for liveness check.

### 3.4 Desktop notifications

- Fire on transition into `needs-input` and `done`.
- Title: agent + session:window. Body: state (and result if error).
- Platform: macOS only (v1).
- Backend (decided 2026-12-08): `osascript -e 'display notification "<body>" with title "<title>"'`.
  - Built into macOS. No dependency. Works from inside tmux. Terminal-independent.
  - Notifications show under "Script Editor" in Notification Center.
  - Escape `\` and `"` in title and body for the AppleScript string literal. Strip control characters. No `eval`.
  - Run detached in the background; never block or fail the hook.
  - Not used: OSC 777/9 terminal escapes (not shown in Ghostty), `terminal-notifier` (unmaintained).
  - Limit: no notification when tmux runs on a remote host over SSH.
- Evidence (2026-12-08, macOS, Ghostty 1.4.0, tmux 3.7b). Earlier "delivered" entries were misread: they came from another tool (Rex) via `osascript`, not from mi5 tests.

| Candidate | Result |
|-----------|--------|
| `osascript` from inside tmux | WORKS: shown in Notification Center under Script Editor (13:13 UTC test, after user adjusted notification settings) |
| `launchctl asuser <uid> osascript` | WORKS: same as above; not needed |
| OSC 777 to client tty | NOT shown (several tests, incl. 13:15:48 UTC with Ghostty unfocused the whole time). One brief unidentified Ghostty banner seen once; not reproducible |
| OSC 777 / OSC 9 to pane tty, plain and tmux-passthrough wrapped | NOT shown |
| `terminal-notifier` | Rejected: unmaintained |

- User setup note (README): if notifications land in Notification Center but no banner shows, set System Settings → Notifications → Script Editor → alert style to Banners or Alerts, and check Focus modes.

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
- Row (one line, changed 2026-12-08): age, state, agent, session:window.pane, cwd, summary. No preview window; the summary moved into the row as the last column. No `capture-pane`.
  - Age: first column, width 4, left-aligned (`%-4s`). Two spaces separate age from state.
  - State, agent, session:window.pane, cwd: as before (padded columns).
  - Summary: last column, so a long summary never pushes other columns out.
  - One line: a row never contains a newline. Title and PR sit on the same line, separated by two spaces. fzf does not wrap rows (default); the terminal width clips the rest.
  - Summary source: transcript file from state key `transcript`. Read when the list is built (`--list`), so it is current on every open and reload.
  - Use the last entry of each type (see 3.2).
  - Title: `custom-title` `customTitle`, else `ai-title` `aiTitle`. Bold (`\e[1m`).
  - PR: `pr-link` as `<prRepository>#<prNumber>` (e.g. `supabase/postgres#2763`). Cyan (`\e[36m`). Shown only if set. A `pr-link` does not mean the session made the PR (review sessions write one too), so the title stays.
  - Either part can show without the other.
  - fzf needs `--ansi` to render the colour in rows.
  - Limit: 320 visible characters for the whole summary (escape codes not counted; the two-space separator counts). Cut the title to fit; the PR is not cut.
  - Fallback: `No summary` when transcript key empty, file missing or unreadable, or no title and no PR. Covers non-Claude agents.
  - Example (summary column shown; `(bold)` and `(cyan)` mark colour):
    ```
    5m    needs-input  claude   main:2.1   ~/Code/postgres   PostgreSQL logrotate 90-day retention  supabase/postgres#2763
                                                              (bold)                                 (cyan)
    ```
- Enter: jump (`switch-client`, `select-window`, `select-pane`).
- Kill pane: `ctrl-x`, active only inside the picker. Asks `Kill <session:window.pane>? [y/N]` first (fzf `execute` runs `mi5 picker --kill`, which reads one key). Only `y` kills; then list reloads.
- Live refresh (slice 7, code done 2026-12-08): rows update while the picker is open.
  - Mechanism: fzf `--listen=<port>` (HTTP API, fzf 0.36+). A background loop in `mi5_picker_interactive` runs `curl -XPOST localhost:<port> -d 'reload-sync("$MI5_BIN" picker --list)'` every 1 s. `reload-sync` (fzf 0.41+) keeps the old rows on screen until the new list is complete. Plain `reload` blanks the list while `--list` runs, which flashed every second. fzf shows a spinner in the info line during each reload and the terminal cursor jumps to it; `--info=hidden` removes the spinner (and the match count).
  - Change-only (2026-12-08): the loop builds the list itself each tick and posts `reload-sync(cat <tmpfile>)` only if it differs from the last list. Any reload redraws and shifts the cursor and typed-text shade, so unchanged ticks post nothing. Seconds-age (`42s`) is masked in the comparison; it updates on the next real change or minute tick. A GET probe each tick ends the loop when fzf is gone. Slice 6 moves age to the first column: update the mask (`sed` in `mi5_picker_interactive`) when merging.
  - `--track` (fzf 0.34+) with `--id-nth=1` (pane id; age column changes every reload) keeps the cursor on the same pane when rows re-sort.
  - Port: random in 20000-39999. No retry on collision in v1.
  - Loop exits when `curl` fails (fzf gone). A `RETURN` trap also kills it.
  - Existing `ctrl-x` bind unchanged. Do not reload while the `[y/N]` prompt is open (it runs in `execute`, which blocks fzf, so no extra code needed; verify).
  - Ceiling: 1 s poll runs `mi5 picker --list` (includes `gc`) every second. Upgrade path: state-file writers post to the port on change. Do only if cost shows.
  - Empty list at open still shows `No agents running` and exits. Agents that appear later do not open the picker.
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
| 1 | Hook to state file | `bin/mi5 hook`, `lib/state.sh`, Bash 4+ check. Wire real Claude Code hooks; log raw payloads | State file shows correct `working`, `needs-input`, `done` transitions in a real session. Section 3.2 corrected against logged payloads |
| 2 | Cleanup | `mi5 gc`: pane gone, agent process gone, server pid changed | bats test for each case. Manual: kill a live agent, state file removed on next hook or picker open |
| 3 | Notifications | `lib/notify.sh`: macOS backend. Fire on `needs-input` and `done` | User sees a real notification on macOS |
| 4 | Picker | `lib/picker.sh`: fzf list, sort, jump, `ctrl-x` kill with `[y/N]`, empty state | Manual run with two agents in different sessions |
| 5 | TPM entry and docs | `mi5.tmux`, `lib/options.sh`, `@mi5_*` options, README, `hooks/` snippets, LICENSE | Fresh TPM install works from README alone |
| 6 | Picker row summary | Hook stores `transcript`. `mi5 picker --list` puts the summary in the last column per 3.6 | bats: title priority (custom over ai), title only, PR only, both, 320-char cut, each fallback. Manual: row shows title in a live Claude session; `/rename` changes it |
| 7 | Picker live refresh | `--listen` + 1 s `reload` loop + `--track`, per 3.6 | Manual: open picker, change an agent state (e.g. answer a permission prompt); row state updates with no keypress and cursor stays on the same pane. Loop process gone after picker closes |

Status (2026-12-08):
- Slices 1-4 code written. `bats test/`: 28/28 pass (bats 1.14.0, macOS). shellcheck clean on `bin/mi5`, `lib/*.sh`.
- Slice 1: DONE (Claude Code live cycle verified 2026-12-08, see 3.2).
- Slice 3: DONE (2026-12-08). `lib/notify.sh` uses `osascript`. User confirmed a real notification from `mi5_notify` arrived (13:18 UTC). Not yet confirmed from a live agent hook.
- Slice 4: interactive fzf UI, Enter jump, `display-popup` not run manually.
- Slice 5: code DONE (2026-12-08): `mi5.tmux`, `README.md`, `LICENSE`. Binding verified on isolated tmux server. Exit check (fresh TPM install by user from README) NOT done. README uses placeholder `<owner>/tmux-mi5`.
- Slice 6: code DONE (2026-12-08). `bats test/`: 40/40 pass; shellcheck clean. `--preview` run on a real transcript printed bold title + cyan `supabase/postgres#2763`. Manual exit check (live fzf popup, ANSI colour render, `/rename`) NOT done. Parser: bash regex, no jq; only `\"` and `\\` unescaped, other JSON escapes show as literal text. The 320 limit counted the newline between lines. SUPERSEDED 2026-12-08: preview removed, summary now a row column (see 3.6); code not yet updated.
- OUTSTANDING FIX: spurious `needs-input` notification. `PermissionRequest` fires even when Claude auto mode approves the call, so `needs-input` notifies at once, then `PostToolUse` sets `working` and `Stop` sets `done` (two notifications back to back). Planned fix: debounce. On a change into `needs-input`, `mi5_hook_update` starts a detached background job that sleeps `@mi5_input_delay` seconds (default about 3), reloads the state file, and notifies only if the state is still `needs-input` and unchanged. `done` still notifies at once. Cost: real prompts notify late by the delay. Alternative (rejected unless verified): skip when payload `permission_mode` is `auto`; misses classifier-blocked prompts and the field is unverified. Needs: option in README and `lib/options.sh`, bats test (state flips to `working` within the delay, no notification).
- Slice 7: code DONE (2026-12-08). `bats test/` 40/40; shellcheck clean. Manual exit check (live popup, state change, loop gone after close) NOT done.
- Known limit: gc matches `pane_current_command` to agent name. Works for native `claude` on macOS (shows `claude`). npm installs may show `node` and get removed.

## 5. Out of scope for v1 (revisit in a future version)

1. Claude stuck states: interrupt leaves state at `working`; denied permission leaves `needs-input`. v1 accepts this. Options later: idle timeout, pane check.
2. Status bar segment.
3. Gemini CLI, border indicators, `install-hooks`, CI, nested tmux, multiple agents per pane.
4. Linux and WSL support (notifications, gc process names). Add after the macOS approach is solid.

## 6. Open questions

None blocking v1.
