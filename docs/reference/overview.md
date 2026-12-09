# Overview

A tmux plugin (TPM), pure Bash 4+, that tracks AI coding agents in tmux panes and across sessions.

- Monitors Claude Code.
- Agents push state through their hooks. No pane scraping (ADR 0001).
- Notifies only when an agent needs input or has finished (including failure). No notifications while working.
- An fzf popup lists agent panes and jumps to one.
- Platform: macOS only. tmux 3.2+. License: MIT.

Terms: see `GLOSSARY.md`. Decisions with trade-offs: see `docs/adr/`.

## Repo structure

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
└── README.md
```

- `mi5.tmux` stays thin: set bindings, call `bin/mi5`.
- One executable (`bin/mi5`), sourced libs. Hooks call `mi5 hook ...`.

## Decisions

Decisions with an ADR: hooks (0001), Bash 4+ (0002), state files (0003), `osascript` (0004).

| Area | Decision |
|------|----------|
| Form | TPM plugin |
| Platform | macOS only |
| tmux | 3.2+ (`display-popup`) |
| License | MIT |
| Agents | Claude Code only |
| Agents per pane | 1. A later hook from another agent overwrites the state file |
| Picker | Requires fzf. Default key `prefix + G` |
| Notifications | Always notify, even if the pane is focused |
| Hook setup | README snippets only (from `hooks/`) |
| Tests | bats |
| Naming | "mi5" is only a name. No theming |

Out of scope: see `scope.md`.

## States and transitions

| State | Meaning | Notifies |
|-------|---------|----------|
| `working` | Agent is thinking or running tools | no |
| `needs-input` | Agent waits for user (question, permission) | yes |
| `done` | Agent finished its turn, success or failure | yes |

- Failure is a `done` with `result=error` when the agent reports it. There is no separate `error` state. The user wants a notification on failure only as a final outcome.
- `working` to `needs-input`: agent asks for input.
- `needs-input` to `working`: agent no longer prompts for input (user answered, agent continues).
- `working` to `done`: agent finishes.
- `done` stays until the user sends new input and the agent starts work again, then `working`. `done` does not clear on pane focus or by timeout.
- Pane gone or agent process gone: state file deleted (see `state-store.md`).
