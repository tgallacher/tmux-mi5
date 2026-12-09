# Verify notification from a live agent hook

Status: ready-for-human

## Problem

- A notification from `mi5_notify` arrived (user confirmed 13:18 UTC, 2026-12-08).
- A notification from a live agent hook is not yet confirmed.

## Context

- Notifications: [notifications.md](../../../docs/reference/notifications.md)
- Hook events: [claude-hooks.md](../../../docs/reference/claude-hooks.md)

## Acceptance criteria

- [ ] Run a live Claude Code agent with the mi5 hooks.
- [ ] A `PermissionRequest` prompt gives a notification.
- [ ] `Stop` gives a notification.
- [ ] Title shows agent and session:window. Body shows the state.
- [ ] If no banner shows, apply the README setup note (Script Editor alert style, Focus modes).

## Comments
