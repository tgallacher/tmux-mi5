#!/usr/bin/env bats
# Needs tmux. Uses an isolated tmux server (-L mi5-test-core) and a temp state dir.

setup() {
  SOCK=mi5-test-core
  TMP=$(mktemp -d)
  export XDG_STATE_HOME=$TMP/state
  # A pane whose process is named "claude" so gc sees a live agent.
  mkdir -p "$TMP/bin"
  # A copy, not a symlink: tmux shows the resolved executable name on macOS.
  cp /bin/sleep "$TMP/bin/claude"
  codesign -s - -f "$TMP/bin/claude" 2> /dev/null || true
  tmux -L "$SOCK" -f /dev/null new-session -d -s t "$TMP/bin/claude 300"
  # Bare `tmux` in the libs follows $TMUX to the isolated server.
  TMUX=$(tmux -L "$SOCK" display-message -p '#{socket_path},#{pid},0')
  export TMUX
  PANE=$(tmux -L "$SOCK" display-message -p '#{pane_id}')
  source "$BATS_TEST_DIRNAME/../lib/state.sh"
}

teardown() {
  tmux -L "$SOCK" kill-server 2> /dev/null || true
  rm -rf "$TMP"
}

@test "write then list round trip" {
  mi5_state_write "$PANE" working "" "" claude t 0 /tmp /tmp/t.jsonl
  run mi5_state_list
  [ "$status" -eq 0 ]
  [[ $output == "$PANE"$'\t'working$'\t\t'claude$'\t'[0-9]*$'\t'/tmp$'\t'/tmp/t.jsonl ]]
}

@test "state file is named server_pid-pane_number" {
  mi5_state_write "$PANE" working "" "" claude t 0 /tmp
  pid=$(tmux -L "$SOCK" display-message -p '#{pid}')
  [ -f "$XDG_STATE_HOME/tmux-mi5/$pid-${PANE#%}" ]
}

@test "gc keeps file of live agent pane" {
  mi5_state_write "$PANE" working "" "" claude t 0 /tmp
  mi5_gc
  [ -n "$(mi5_state_list)" ]
}

@test "gc removes file of dead pane" {
  mi5_state_write "%999" working "" "" claude t 0 /tmp
  [ -n "$(mi5_state_list)" ]
  mi5_gc
  [ -z "$(mi5_state_list)" ]
}

@test "gc removes file when pane no longer runs the agent" {
  mi5_state_write "$PANE" working "" "" otheragent t 0 /tmp
  mi5_gc
  [ -z "$(mi5_state_list)" ]
}

@test "gc removes file of another server pid" {
  mkdir -p "$XDG_STATE_HOME/tmux-mi5"
  printf 'state=working\nagent=claude\n' > "$XDG_STATE_HOME/tmux-mi5/1-${PANE#%}"
  mi5_gc
  [ -z "$(ls "$XDG_STATE_HOME/tmux-mi5")" ]
}
