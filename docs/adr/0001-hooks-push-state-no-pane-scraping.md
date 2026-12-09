# Hooks push state, no pane scraping

The agent calls `mi5 hook` on each state change. mi5 does not read pane output (`capture-pane`) to guess the state. Hooks give exact events and survive output format changes. Scraping breaks when the agent UI changes.

## Consequences

- mi5 knows only the events the agent exposes. Some cases have no event: interrupt and denied permission (see `.scratch/stuck-states`).
- Each supported agent needs a hook mapping (see `docs/reference/claude-hooks.md`).
