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

# Writes the state file of $PANE_B with the given transcript path.
write_state() {
  local server_pid
  server_pid=$(tmux display -p '#{pid}')
  printf 'state=done\nagent=claude\ntranscript=%s\n' "$1" \
    >"$XDG_STATE_HOME/tmux-mi5/${server_pid}-${PANE_B#%}"
}

# Writes a fixture transcript from the given JSONL lines; sets $TRANSCRIPT.
write_transcript() {
  TRANSCRIPT=$BATS_TEST_TMPDIR/transcript.jsonl
  printf '%s\n' "$@" >"$TRANSCRIPT"
  write_state "$TRANSCRIPT"
}

AI='{"type":"ai-title","aiTitle":"AI title","sessionId":"s"}'
CUSTOM='{"type":"custom-title","customTitle":"Custom title","sessionId":"s"}'
PR='{"type":"pr-link","sessionId":"s","prNumber":2763,"prUrl":"https://github.com/supabase/postgres/pull/2763","prRepository":"supabase/postgres","timestamp":"t"}'
NOISE='{"type":"last-prompt","lastPrompt":"hello"}'

BOLD=$'\e[1m'
CYAN=$'\e[36m'
RESET=$'\e[0m'

@test "--preview prefers custom title over ai title" {
  write_transcript "$AI" "$CUSTOM" "$NOISE"
  run mi5_picker --preview "$PANE_B"
  [ "$status" -eq 0 ]
  [ "$output" == "${BOLD}Custom title${RESET}" ]
}

@test "--preview shows ai title alone" {
  write_transcript "$NOISE" "$AI"
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "${BOLD}AI title${RESET}" ]
}

@test "--preview shows PR alone" {
  write_transcript "$NOISE" "$PR"
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "${CYAN}supabase/postgres#2763${RESET}" ]
}

@test "--preview shows title then PR" {
  write_transcript "$AI" "$PR"
  run mi5_picker --preview "$PANE_B"
  [ "${lines[0]}" == "${BOLD}AI title${RESET}" ]
  [ "${lines[1]}" == "${CYAN}supabase/postgres#2763${RESET}" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "--preview uses the last entry of each type" {
  write_transcript \
    '{"type":"ai-title","aiTitle":"Old"}' \
    '{"type":"pr-link","prNumber":1,"prRepository":"a/old"}' \
    '{"type":"ai-title","aiTitle":"New"}' \
    '{"type":"pr-link","prNumber":2,"prRepository":"a/new"}'
  run mi5_picker --preview "$PANE_B"
  [ "${lines[0]}" == "${BOLD}New${RESET}" ]
  [ "${lines[1]}" == "${CYAN}a/new#2${RESET}" ]
}

@test "--preview cuts the title to 320 visible characters" {
  long=$(printf 'x%.0s' {1..400})
  write_transcript "{\"type\":\"ai-title\",\"aiTitle\":\"$long\"}"
  run mi5_picker --preview "$PANE_B"
  plain=$(printf '%s' "$output" | sed $'s/\e\\[[0-9]*m//g')
  [ "${#plain}" -eq 320 ]
}

@test "--preview counts characters, not bytes, for multibyte titles" {
  long=$(printf 'é%.0s' {1..400})
  write_transcript "{\"type\":\"ai-title\",\"aiTitle\":\"$long\"}"
  run mi5_picker --preview "$PANE_B"
  expected=$(printf 'é%.0s' {1..320})
  [ "$output" == "${BOLD}${expected}${RESET}" ]
}

@test "--preview cuts the title, not the PR line, when both are shown" {
  long=$(printf 'x%.0s' {1..400})
  write_transcript "{\"type\":\"ai-title\",\"aiTitle\":\"$long\"}" "$PR"
  run mi5_picker --preview "$PANE_B"
  [ "${lines[1]}" == "${CYAN}supabase/postgres#2763${RESET}" ]
  plain=$(printf '%s' "$output" | sed $'s/\e\\[[0-9]*m//g')
  # 320 characters including the newline between the lines.
  [ "${#plain}" -eq 320 ]
}

@test "--preview prints No summary when the transcript key is empty" {
  write_state ""
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "No summary" ]
}

@test "--preview prints No summary when there is no state file" {
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "No summary" ]
}

@test "--preview prints No summary when the transcript file is missing" {
  write_state "$BATS_TEST_TMPDIR/missing.jsonl"
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "No summary" ]
}

@test "--preview prints No summary when no entry matches" {
  write_transcript "$NOISE" '{"type":"agent-name","agentName":"x"}'
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "No summary" ]
}

@test "--preview strips control characters from titles" {
  write_transcript '{"type":"ai-title","aiTitle":"a\u001b[31mb\u0007c"}' \
    "$(printf '{"type":"custom-title","customTitle":"x\033[31my\007z"}')"
  run mi5_picker --preview "$PANE_B"
  [ "$output" == "${BOLD}x[31myz${RESET}" ]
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
