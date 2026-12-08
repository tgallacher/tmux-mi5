#!/usr/bin/env bash
# Read @mi5_* tmux options with defaults.

# Usage: mi5_option <name> <default>
mi5_option() {
  local value
  value=$(tmux show-option -gqv "@mi5_$1" 2>/dev/null)
  printf '%s\n' "${value:-$2}"
}
