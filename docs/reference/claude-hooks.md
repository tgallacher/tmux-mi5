# Claude Code hooks

## Hook ingestion

- CLI: `mi5 hook <agent> <event>`. Reads the agent payload from stdin where provided.
- Pane from `$TMUX_PANE`. No-op outside tmux.
- Always exit 0. A hook must never break the agent.
- Setup: README snippets from `hooks/claude.json`. The user pastes them into the agent config.

## Event mapping

| State | Claude Code event |
|-------|-------------------|
| working | `UserPromptSubmit`, `PostToolUse` |
| needs-input | `PermissionRequest`, `Notification` (`elicitation_dialog`) |
| done | `Stop` |
| done (error) | `StopFailure` (`error`: rate_limit, authentication_failed, server_error, ...) |
| cleared | `SessionEnd` (1.5 s default budget) + process check |

## Live verification (2026-12-08, Claude Code 2.1.337, `MI5_DEBUG=1`)

- Full cycle confirmed in pane `%116`: `UserPromptSubmit` (working), `PermissionRequest` (needs-input, notification sent), `PostToolUse` (working), `Stop` (done, notification sent), `SessionEnd` (state file deleted, `reason=prompt_input_exit`).
- AskUserQuestion fires `PermissionRequest` with `tool_name=AskUserQuestion`. Already mapped to needs-input. No extra event needed.
- `Notification` `permission_prompt` fires about 6 s after `PermissionRequest`. Ignored as intended.
- `Notification` `idle_prompt` fires about 60 s after `Stop`. Ignored as intended.
- Unexplained, not reproduced: in an earlier run (12:48-12:49 UTC) `PostToolUse` and `Stop` were logged for `%116` but the state file stayed `needs-input`. Errors were discarded then. Debug mode now logs hook env, stderr and the written state, so a repeat will show the cause. See `.scratch/stuck-states`.

## Docs research (read 2026-12-07 at code.claude.com/docs/en/hooks)

The `PermissionRequest` and `PreToolUse` sections came from fetch summaries.

- Hooks live in `~/.claude/settings.json` (also project and local settings, plugins). Command hooks get JSON on stdin with `session_id`, `cwd`, `hook_event_name`.
- `PermissionRequest` fires at once when a tool call needs approval. `Notification` with `notification_type=permission_prompt` fires only after about 6 s idle. Use `PermissionRequest`.
- `Notification` `idle_prompt` fires about 60 s after the turn finished. Ignore it: state is already `done`.
- `StopFailure` fires instead of `Stop` on API error. It gives `result=error` with an `error` code.
- No event reports the user's permission answer. After approval, `PostToolUse` flips to `working`.
- `SessionEnd` `reason`: clear, resume, logout, prompt_input_exit, other. Ctrl-C behaviour is undocumented. The process check covers it.
- Hook stdin also has `transcript_path` (per docs; not yet seen in mi5 debug logs). Path: `~/.claude/projects/<encoded-cwd>/<session_id>.jsonl`.

## Gaps

- `Stop` does not fire on user interrupt. State stays `working`. `PostToolUseFailure` has optional `is_interrupt`. Unverified if it covers a mid-turn Esc. See `.scratch/stuck-states`.
- A user denying a permission prompt has no event. State stays `needs-input` until the next `PostToolUse`, `Stop` or `UserPromptSubmit`. See `.scratch/stuck-states`.
- `PermissionRequest` fires even when Claude auto mode approves the call. mi5 delays the `needs-input` notification to hide this (see [notifications.md](notifications.md)).

## Transcript entries

Local check 2026-12-08 of the 30 most recent transcripts. The format is internal and undocumented. It may change.

| `type` | Fields | Notes |
|--------|--------|-------|
| `pr-link` | `prUrl`, `prNumber`, `prRepository`, `timestamp` | Written when the agent run links a PR |
| `custom-title` | `customTitle` | Set by `/rename` |
| `ai-title` | `aiTitle` | Generated title |
| `agent-name` | `agentName` | Same value as `customTitle` in samples. Not used |
| `last-prompt` | `lastPrompt` | Last user prompt. Not used |

- Entries repeat (one file had 69 `ai-title` lines). The last entry of a type wins.
- No `type: summary` entry seen.
