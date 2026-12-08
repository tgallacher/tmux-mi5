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
  TMUX=$(tmux -L "$SOCK" display-message -p '#{socket_path},#{pid},0')
  TMUX_PANE=$(tmux -L "$SOCK" display-message -p '#{pane_id}')
  export TMUX TMUX_PANE
  MI5=$BATS_TEST_DIRNAME/../bin/mi5
  PID=$(tmux -L "$SOCK" display-message -p '#{pid}')
  FILE=$XDG_STATE_HOME/tmux-mi5/$PID-${TMUX_PANE#%}
}

teardown() {
  tmux -L "$SOCK" kill-server 2> /dev/null || true
  rm -rf "$TMP"
}

@test "hook exits 0 outside tmux and writes nothing" {
  unset TMUX TMUX_PANE
  run "$MI5" hook claude Stop <<< '{}'
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_STATE_HOME/tmux-mi5" ]
}

@test "hook exits 0 for unknown event and agent" {
  run "$MI5" hook claude Bogus <<< '{}'
  [ "$status" -eq 0 ]
  run "$MI5" hook nobody Stop <<< '{}'
  [ "$status" -eq 0 ]
  [ ! -f "$FILE" ]
}

@test "claude event to state mapping" {
  "$MI5" hook claude UserPromptSubmit <<< '{}'
  grep -qx 'state=working' "$FILE"
  "$MI5" hook claude PermissionRequest <<< '{}'
  grep -qx 'state=needs-input' "$FILE"
  "$MI5" hook claude PostToolUse <<< '{}'
  grep -qx 'state=working' "$FILE"
  "$MI5" hook claude Stop <<< '{}'
  grep -qx 'state=done' "$FILE"
  grep -qx 'agent=claude' "$FILE"
}

@test "claude Notification: only elicitation_dialog counts" {
  "$MI5" hook claude UserPromptSubmit <<< '{}'
  "$MI5" hook claude Notification <<< '{"notification_type":"idle_prompt"}'
  grep -qx 'state=working' "$FILE"
  "$MI5" hook claude Notification <<< '{"notification_type":"elicitation_dialog"}'
  grep -qx 'state=needs-input' "$FILE"
}

@test "StopFailure sets done, result=error and error code" {
  "$MI5" hook claude StopFailure <<< '{"error":"rate_limit"}'
  grep -qx 'state=done' "$FILE"
  grep -qx 'result=error' "$FILE"
  grep -qx 'error=rate_limit' "$FILE"
}

@test "SessionEnd deletes the state file" {
  "$MI5" hook claude UserPromptSubmit <<< '{}'
  [ -f "$FILE" ]
  "$MI5" hook claude SessionEnd <<< '{}'
  [ ! -f "$FILE" ]
}

@test "hook stores transcript_path as transcript" {
  "$MI5" hook claude Stop <<< '{"session_id":"s","transcript_path":"/tmp/t.jsonl"}'
  grep -qx 'transcript=/tmp/t.jsonl' "$FILE"
}

@test "hook leaves transcript empty when the payload has no transcript_path" {
  "$MI5" hook claude Stop <<< '{}'
  grep -qx 'transcript=' "$FILE"
}

@test "MI5_DEBUG=1 appends to debug.log" {
  MI5_DEBUG=1 "$MI5" hook claude Stop <<< '{"a":1}'
  grep -q 'claude Stop {"a":1}' "$XDG_STATE_HOME/tmux-mi5/debug.log"
}

@test "unknown subcommand exits 2" {
  run "$MI5" bogus
  [ "$status" -eq 2 ]
}
