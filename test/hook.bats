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

  # Stub osascript: records each call as one line in $RECORD. Never shows a real notification.
  RECORD=$TMP/notifications
  cat > "$TMP/bin/osascript" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MI5_STUB_RECORD"
STUB
  chmod +x "$TMP/bin/osascript"
  export MI5_STUB_RECORD=$RECORD
  export PATH="$TMP/bin:$PATH"
}

# Number of recorded notifications.
notifications() {
  if [[ -f $RECORD ]]; then wc -l < "$RECORD" | tr -d ' '; else echo 0; fi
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

@test "needs-input that flips to working inside the delay sends no notification" {
  tmux -L "$SOCK" set -g @mi5_input_delay 1
  "$MI5" hook claude PermissionRequest <<< '{}'
  "$MI5" hook claude PostToolUse <<< '{}'
  sleep 2 # wait past the delay, then assert that nothing arrived
  [ "$(notifications)" -eq 0 ]
}

@test "needs-input unchanged past the delay sends one notification" {
  tmux -L "$SOCK" set -g @mi5_input_delay 1
  "$MI5" hook claude PermissionRequest <<< '{}'
  [ "$(notifications)" -eq 0 ]
  for _ in $(seq 1 40); do
    [[ $(notifications) -eq 1 ]] && break
    sleep 0.1
  done
  [ "$(notifications)" -eq 1 ]
  grep -q 'needs-input' "$RECORD"
}

@test "done notifies at once, without the input delay" {
  tmux -L "$SOCK" set -g @mi5_input_delay 5
  "$MI5" hook claude Stop <<< '{}'
  for _ in $(seq 1 20); do
    [[ $(notifications) -eq 1 ]] && break
    sleep 0.1
  done
  [ "$(notifications)" -eq 1 ]
  grep -q 'done' "$RECORD"
}
