#!/usr/bin/env bash
# Per-pane state files. One file per pane: <state_dir>/<server_pid>-<pane_number>.
# Content: key=value lines (state, result, error, agent, updated, session, window, cwd, transcript).

# Filled by mi5_state_load.
declare -gA MI5_STATE=()

mi5_state_dir() {
  local dir="${XDG_STATE_HOME:-$HOME/.local/state}/tmux-mi5"
  mkdir -p "$dir"
  printf '%s\n' "$dir"
}

mi5_server_pid() {
  tmux display-message -p '#{pid}'
}

# Usage: mi5_state_file <pane_id>   (pane id with leading %, e.g. %17)
mi5_state_file() {
  printf '%s/%s-%s\n' "$(mi5_state_dir)" "$(mi5_server_pid)" "${1#%}"
}

# Usage: mi5_state_load <file>
# Fills MI5_STATE. Returns 1 if the file does not exist.
mi5_state_load() {
  local key value
  MI5_STATE=()
  [[ -f $1 ]] || return 1
  while IFS='=' read -r key value; do
    MI5_STATE[$key]=$value
  done < "$1"
}

# Usage: mi5_state_write <pane_id> <state> <result> <error> <agent> <session> <window> <cwd> [transcript]
# Atomic: temp file in the same directory, then mv.
mi5_state_write() {
  local file tmp
  file=$(mi5_state_file "$1")
  tmp=$(mktemp "$(dirname "$file")/.tmp.XXXXXX") || return 1
  {
    printf 'state=%s\n' "${2//$'\n'/ }"
    printf 'result=%s\n' "${3//$'\n'/ }"
    printf 'error=%s\n' "${4//$'\n'/ }"
    printf 'agent=%s\n' "${5//$'\n'/ }"
    printf 'updated=%s\n' "$(date +%s)"
    printf 'session=%s\n' "${6//$'\n'/ }"
    printf 'window=%s\n' "${7//$'\n'/ }"
    printf 'cwd=%s\n' "${8//$'\n'/ }"
    printf 'transcript=%s\n' "${9//$'\n'/ }"
  } > "$tmp"
  mv "$tmp" "$file"
}

# Usage: mi5_state_delete <pane_id>
mi5_state_delete() {
  rm -f "$(mi5_state_file "$1")"
}

# Prints: pane_id<TAB>state<TAB>result<TAB>agent<TAB>updated<TAB>cwd<TAB>transcript
# Only files of the current tmux server.
mi5_state_list() {
  local dir pid file name
  dir=$(mi5_state_dir)
  pid=$(mi5_server_pid)
  for file in "$dir/$pid"-*; do
    [[ -f $file ]] || continue
    name=${file##*/}
    mi5_state_load "$file"
    printf '%%%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "${name#*-}" \
      "${MI5_STATE[state]-}" \
      "${MI5_STATE[result]-}" \
      "${MI5_STATE[agent]-}" \
      "${MI5_STATE[updated]-}" \
      "${MI5_STATE[cwd]-}" \
      "${MI5_STATE[transcript]-}"
  done
}

# Delete state files that are stale: other server, pane gone, or agent gone.
# pane_current_command for Claude Code (native binary, macOS) is "claude"
# (checked with a live pane on tmux 3.7b).
# ponytail: substring match on the agent name. Ceiling: installs where the
# process shows as "node" or a version number (npm install, Linux versioned
# binary) look like a dead agent and get deleted. Fix then: accept those too.
mi5_gc() {
  local dir pid panes id cmd file name pane
  local -A command_of=()

  # No tmux server reachable: nothing can be judged, delete nothing.
  panes=$(tmux list-panes -a -F '#{pane_id}'$'\t''#{pane_current_command}') || return 0
  while IFS=$'\t' read -r id cmd; do
    command_of[$id]=$cmd
  done <<< "$panes"

  dir=$(mi5_state_dir)
  pid=$(mi5_server_pid)
  for file in "$dir"/*-*; do
    [[ -f $file ]] || continue
    name=${file##*/}
    pane="%${name#*-}"
    mi5_state_load "$file"
    if [[ ${name%%-*} != "$pid" ||
          -z ${command_of[$pane]+set} ||
          ${command_of[$pane]} != *"${MI5_STATE[agent]-?}"* ]]; then
      rm -f "$file"
    fi
  done
}
