# Retry on picker port collision

Status: ready-for-agent

## Problem

- The picker picks a random port in 20000-39999 for `fzf --listen`.
- On a collision fzf fails to listen. v1 has no retry.

## Context

- Live refresh: [picker.md](../../../docs/reference/picker.md)

## Acceptance criteria

- [ ] If fzf cannot listen on the port, pick a new random port in 20000-39999 and retry.
- [ ] Retries are bounded.
- [ ] The picker still opens and the refresh loop uses the final port.
- [ ] bats test for the retry path.
- [ ] shellcheck is clean. `bats test/` passes.

## Comments
