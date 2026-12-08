#!/usr/bin/env bats
# Tests for lib/picker.sh sub-modes. Uses an isolated tmux server.

setup() {
  export TMUX_SOCKET=mi5-test-picker
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  export HOME_ORIG=$HOME
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$XDG_STATE_HOME/tmux-mi5" "$HOME"
  unset TMUX

  tmux() { command tmux -L "$TMUX_SOCKET" "$@"; }
  export -f tmux

  tmux kill-server 2>/dev/null || true
  tmux -f /dev/null new-session -d -s alpha -x 120 -y 30 'sleep 600'
  PANE_A=$(tmux display -p -t alpha '#{pane_id}')
  PANE_B=$(tmux split-window -d -P -F '#{pane_id}' -t alpha 'sleep 600')
  PANE_C=$(tmux split-window -d -P -F '#{pane_id}' -t alpha 'sleep 600')
  export PANE_A PANE_B PANE_C

  NOW=$(date +%s)
  export NOW
  # Fake state list: working (old), done+error (newer), needs-input, done (newest).
  export LIST_FILE="$BATS_TEST_TMPDIR/list.tsv"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 7200)) "$HOME/proj" \
    "$PANE_B" "done" error claude $((NOW - 300)) /srv/x \
    "$PANE_C" needs-input "" claude $((NOW - 30)) "$HOME" >"$LIST_FILE"

  # shellcheck disable=SC2329
  mi5_state_list() { cat "$LIST_FILE"; }

  # shellcheck source=../lib/picker.sh
  source "$BATS_TEST_DIRNAME/../lib/picker.sh"
}

teardown() {
  tmux kill-server 2>/dev/null || true
}

@test "--list sorts needs-input, done, working" {
  run mi5_picker --list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [[ ${lines[0]} == "$PANE_C"$'\t'* ]]
  [[ ${lines[1]} == "$PANE_B"$'\t'* ]]
  [[ ${lines[2]} == "$PANE_A"$'\t'* ]]
}

@test "--list sorts newest first within a group" {
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" "done" "" claude $((NOW - 600)) /a \
    "$PANE_B" "done" "" claude $((NOW - 60)) /b >"$LIST_FILE"
  run mi5_picker --list
  [[ ${lines[0]} == "$PANE_B"$'\t'* ]]
  [[ ${lines[1]} == "$PANE_A"$'\t'* ]]
}

@test "--list formats marker, live label, home as ~, age" {
  run mi5_picker --list
  [[ ${lines[0]} == *needs-input*claude*alpha:0.1*"~"*30s ]]
  [[ ${lines[1]} == *'done!'*claude*alpha:0.2*/srv/x*5m ]]
  [[ ${lines[2]} == *working*claude*alpha:0.0*"~/proj"*2h ]]
}

@test "--preview prints metadata with ISO 8601 UTC time" {
  server_pid=$(tmux display -p '#{pid}')
  cat >"$XDG_STATE_HOME/tmux-mi5/${server_pid}-${PANE_B#%}" <<STATE
state=done
result=error
error=boom
agent=claude
updated=1700000000
cwd=/srv/x
STATE
  run mi5_picker --preview "$PANE_B"
  [ "$status" -eq 0 ]
  [[ $output == *'state:    done'* ]]
  [[ $output == *'result:   error'* ]]
  [[ $output == *'error:    boom'* ]]
  [[ $output == *'agent:    claude'* ]]
  [[ $output == *'cwd:      /srv/x'* ]]
  [[ $output == *'updated:  2023-11-14T22:13:20Z'* ]]
}

@test "--preview falls back to mi5_state_list without a state file" {
  run mi5_picker --preview "$PANE_C"
  [[ $output == *'state:    needs-input'* ]]
  [[ $output == *'updated:  '*Z ]]
}

@test "--kill with n keeps the pane" {
  run mi5_picker --kill "$PANE_B" <<<"n"
  [ "$status" -eq 0 ]
  tmux list-panes -a -F '#{pane_id}' | grep -qx "$PANE_B"
}

@test "--kill with empty input keeps the pane" {
  run mi5_picker --kill "$PANE_B" <<<""
  tmux list-panes -a -F '#{pane_id}' | grep -qx "$PANE_B"
}

@test "--kill with y kills the pane" {
  run mi5_picker --kill "$PANE_B" <<<"y"
  [ "$status" -eq 0 ]
  run bash -c "tmux list-panes -a -F '#{pane_id}' | grep -qx '$PANE_B'"
  [ "$status" -ne 0 ]
}
