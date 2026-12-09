# Bash 4+ only

The plugin is pure Bash 4+ (`#!/usr/bin/env bash`). It uses no other runtime. macOS ships Bash 3.2, so macOS users need Homebrew bash. `mi5.tmux` and `bin/mi5` check `BASH_VERSINFO[0] >= 4` at start. If the version is lower, they print `tmux-mi5 needs Bash 4+ (found X). On macOS: brew install bash` and exit 1. `bin/mi5` prints to stderr and, inside tmux, runs `tmux display-message`. `mi5.tmux` uses `tmux display-message` only.

## Consequences

- Code can use Bash 4 features without a Bash 3.2 fallback.
- Users on a stock macOS shell must install a newer bash first.
