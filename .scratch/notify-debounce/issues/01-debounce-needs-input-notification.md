# Debounce the needs-input notification

Status: ready-for-agent

## Problem

- `PermissionRequest` fires even when Claude auto mode approves the call.
- `needs-input` notifies at once. Then `PostToolUse` sets `working` and `Stop` sets `done`.
- The user gets two notifications back to back. The first one is false.

## Context

- Hook events: [claude-hooks.md](../../../docs/reference/claude-hooks.md)
- Notifications: [notifications.md](../../../docs/reference/notifications.md)
- Options: [config.md](../../../docs/reference/config.md)

## Plan

- On a change into `needs-input`, `mi5_hook_update` starts a detached background job.
- The job sleeps `@mi5_input_delay` seconds (default 3).
- The job reloads the state file.
- The job notifies only if the state is still `needs-input` and `updated` is unchanged.
- `done` notifies at once.
- Cost: real prompts notify late by the delay.

Rejected alternative: skip the notification when payload `permission_mode` is `auto`.
- The field is unverified.
- It misses prompts that the classifier blocks.

## Acceptance criteria

- [ ] `@mi5_input_delay` is read in `lib/options.sh` (default 3).
- [ ] Option is documented in `README.md` and `docs/reference/config.md` (remove "planned").
- [ ] bats test: state flips to `working` within the delay, no notification is sent.
- [ ] bats test: state stays `needs-input`, notification is sent after the delay.
- [ ] The background job is detached. It never blocks or fails the hook. The hook always exits 0.
- [ ] `done` still notifies at once.
- [ ] shellcheck is clean.
- [ ] `bats test/` passes.

## Comments
