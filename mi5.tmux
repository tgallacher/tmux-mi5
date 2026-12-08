#!/usr/bin/env bash
# tmux-mi5 TPM entry point. Binds the picker key.

if (( BASH_VERSINFO[0] < 4 )); then
  tmux display-message "tmux-mi5 needs Bash 4+ (found $BASH_VERSION). On macOS: brew install bash"
  exit 1
fi

# Absolute path of this directory. A relative path closes the popup at once.
plugin_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)

key=$(tmux show-option -gqv "@mi5_key_picker")
key=${key:-g}

tmux bind-key "$key" display-popup -E -w 80% -h 60% "\"$plugin_dir/bin/mi5\" picker"
