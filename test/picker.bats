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
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 7200)) "$HOME/proj" "" \
    "$PANE_B" "done" error claude $((NOW - 300)) /srv/x "" \
    "$PANE_C" needs-input "" claude $((NOW - 30)) "$HOME" "" >"$LIST_FILE"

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
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" "done" "" claude $((NOW - 600)) /a "" \
    "$PANE_B" "done" "" claude $((NOW - 60)) /b "" >"$LIST_FILE"
  run mi5_picker --list
  [[ ${lines[0]} == "$PANE_B"$'\t'* ]]
  [[ ${lines[1]} == "$PANE_A"$'\t'* ]]
}

@test "--list formats marker, live label, home as ~, age" {
  run mi5_picker --list
  [[ ${lines[0]} == *30s*needs-input*alpha:0.1*"~"* ]]
  [[ ${lines[1]} == *5m*'done!'*alpha:0.2*/srv/x* ]]
  [[ ${lines[2]} == *2h*working*alpha:0.0*"~/proj"* ]]
}

@test "--list puts age first, then state, as separate tab fields" {
  run mi5_picker --list
  [[ ${lines[0]} == "$PANE_C"$'\t'"30s  "$'\t'"needs-input"$'\t'* ]]
  [[ ${lines[1]} == "$PANE_B"$'\t'"5m   "$'\t'"done!      "$'\t'* ]]
}

@test "search ignores age and state but matches other columns" {
  command -v fzf >/dev/null || skip 'fzf not installed'
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" "done" "" claude $((NOW - 60)) /dot-files "" \
    "$PANE_B" "done" "" claude $((NOW - 30)) /srv/x "" >"$LIST_FILE"
  search() { mi5_picker --list | fzf --filter="$1" --exact "${MI5_PICKER_MATCH_FLAGS[@]}"; }
  run search done
  [ -z "$output" ]
  run search 30s
  [ -z "$output" ]
  run search 1m
  [ -z "$output" ]
  run search dot
  [ "${#lines[@]}" -eq 1 ]
  [[ $output == "$PANE_A"$'\t'* ]]
}

@test "--list gives one line per agent, summaries included" {
  write_transcript "$AI" "$PR"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 7200)) /a "$TRANSCRIPT" \
    "$PANE_C" needs-input "" claude $((NOW - 30)) /c "" >>"$LIST_FILE"
  run mi5_picker --list
  [ "${#lines[@]}" -eq 3 ]
  [[ ${lines[2]} == *"AI title"*"supabase/postgres#2763"* ]]
}

# Prints the 0-based visible column where the summary starts in a row.
summary_column() {
  local plain=${1#*$'\t'}
  plain=$(printf '%s' "$plain" | sed $'s/\e\\[[0-9;]*m//g')
  local prefix=${plain%%SUMMARY*}
  printf '%s' "${#prefix}"
}

@test "--list aligns the summary column when a cwd exceeds the width cap" {
  long=/very/long/path/that/is/over/thirty/characters/deep
  write_transcript '{"type":"ai-title","aiTitle":"SUMMARY"}'
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 60)) "$long" "$TRANSCRIPT" \
    "$PANE_B" working "" codex $((NOW - 30)) /a "$TRANSCRIPT" >"$LIST_FILE"
  run mi5_picker --list
  [ "${#lines[@]}" -eq 2 ]
  [ "$(summary_column "${lines[0]}")" -eq "$(summary_column "${lines[1]}")" ]
}

@test "--list shortens cwd to the last 2 segments with a leading ellipsis" {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 60)) "$HOME/Code/tgallacher/tmux-mi6" "" \
    "$PANE_B" working "" claude $((NOW - 30)) /srv/x "" \
    "$PANE_C" working "" claude $((NOW - 20)) "$HOME/proj" "" >"$LIST_FILE"
  run mi5_picker --list
  [[ ${lines[2]} == *" …/tgallacher/tmux-mi6 "* ]]
  [[ ${lines[1]} == *" /srv/x "* ]]
  [[ ${lines[0]} == *" ~/proj "* ]]
}

@test "--list cuts a long cwd from the left to 24 characters" {
  out=$(mi5_picker_short_cwd /a/bbbbbbbbbbbbbbbbbbbbbbbbbbbb/cc)
  [ "$out" = "…bbbbbbbbbbbbbbbbbbbb/cc" ]
  [ "${#out}" -eq 24 ]
}

@test "--list shows no cwd for an empty cwd" {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 60)) "" "" >"$LIST_FILE"
  run mi5_picker --list
  [[ ${lines[0]} == *" no cwd "* ]]
}

@test "--list aligns the summary column by characters for multibyte cwds" {
  write_transcript '{"type":"ai-title","aiTitle":"SUMMARY"}'
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_A" working "" claude $((NOW - 60)) /café/éééé "$TRANSCRIPT" \
    "$PANE_B" working "" claude $((NOW - 30)) /abcdefghij "$TRANSCRIPT" >"$LIST_FILE"
  run mi5_picker --list
  [ "$(summary_column "${lines[0]}")" -eq "$(summary_column "${lines[1]}")" ]
}

# Writes a fixture transcript from the given JSONL lines; sets $TRANSCRIPT.
# Points the fake state list for $PANE_B at it.
write_transcript() {
  TRANSCRIPT=$BATS_TEST_TMPDIR/transcript.jsonl
  printf '%s\n' "$@" >"$TRANSCRIPT"
  set_transcript "$TRANSCRIPT"
}

# Sets the transcript field of $PANE_B in the fake state list.
set_transcript() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$PANE_B" "done" "" claude $((NOW - 300)) /srv/x "$1" >"$LIST_FILE"
}

# Prints the summary column (last column) of the only row.
row_summary() {
  local row
  row=$(mi5_picker --list)
  # Drop everything up to and including the cwd and its separator. Width-
  # independent: the fixture cwd is /srv/x.
  printf '%s' "${row#*"/srv/x "}"
}

AI='{"type":"ai-title","aiTitle":"AI title","sessionId":"s"}'
CUSTOM='{"type":"custom-title","customTitle":"Custom title","sessionId":"s"}'
PR='{"type":"pr-link","sessionId":"s","prNumber":2763,"prUrl":"https://github.com/supabase/postgres/pull/2763","prRepository":"supabase/postgres","timestamp":"t"}'
NOISE='{"type":"last-prompt","lastPrompt":"hello"}'

BOLD=$'\e[1m'
CYAN=$'\e[36m'
RESET=$'\e[0m'

@test "summary prefers custom title over ai title" {
  write_transcript "$AI" "$CUSTOM" "$NOISE"
  [ "$(row_summary)" == "${BOLD}Custom title${RESET}" ]
}

@test "summary shows ai title alone" {
  write_transcript "$NOISE" "$AI"
  [ "$(row_summary)" == "${BOLD}AI title${RESET}" ]
}

@test "summary shows PR alone" {
  write_transcript "$NOISE" "$PR"
  [ "$(row_summary)" == "${CYAN}supabase/postgres#2763${RESET}" ]
}

@test "summary shows title and PR on one line, two spaces apart" {
  write_transcript "$AI" "$PR"
  [ "$(row_summary)" == "${BOLD}AI title${RESET}  ${CYAN}supabase/postgres#2763${RESET}" ]
}

@test "summary uses the last entry of each type" {
  write_transcript \
    '{"type":"ai-title","aiTitle":"Old"}' \
    '{"type":"pr-link","prNumber":1,"prRepository":"a/old"}' \
    '{"type":"ai-title","aiTitle":"New"}' \
    '{"type":"pr-link","prNumber":2,"prRepository":"a/new"}'
  [ "$(row_summary)" == "${BOLD}New${RESET}  ${CYAN}a/new#2${RESET}" ]
}

@test "summary cuts the title to 320 visible characters" {
  long=$(printf 'x%.0s' {1..400})
  write_transcript "{\"type\":\"ai-title\",\"aiTitle\":\"$long\"}"
  plain=$(row_summary | sed $'s/\e\\[[0-9]*m//g')
  [ "${#plain}" -eq 320 ]
}

@test "summary counts characters, not bytes, for multibyte titles" {
  long=$(printf 'é%.0s' {1..400})
  write_transcript "{\"type\":\"ai-title\",\"aiTitle\":\"$long\"}"
  expected=$(printf 'é%.0s' {1..320})
  [ "$(row_summary)" == "${BOLD}${expected}${RESET}" ]
}

@test "summary cuts the title, not the PR, when both are shown" {
  long=$(printf 'x%.0s' {1..400})
  write_transcript "{\"type\":\"ai-title\",\"aiTitle\":\"$long\"}" "$PR"
  out=$(row_summary)
  [[ $out == *"  ${CYAN}supabase/postgres#2763${RESET}" ]]
  plain=$(printf '%s' "$out" | sed $'s/\e\\[[0-9]*m//g')
  # 320 characters including the two-space separator.
  [ "${#plain}" -eq 320 ]
}

@test "summary is No summary when the transcript field is empty" {
  set_transcript ""
  [ "$(row_summary)" == "No summary" ]
}

@test "summary is No summary when the transcript file is missing" {
  set_transcript "$BATS_TEST_TMPDIR/missing.jsonl"
  [ "$(row_summary)" == "No summary" ]
}

@test "summary is No summary when the transcript file is unreadable" {
  write_transcript "$AI"
  chmod 000 "$TRANSCRIPT"
  [ "$(row_summary)" == "No summary" ]
}

@test "summary is No summary when no entry matches" {
  write_transcript "$NOISE" '{"type":"agent-name","agentName":"x"}'
  [ "$(row_summary)" == "No summary" ]
}

@test "summary strips control characters from titles" {
  write_transcript '{"type":"ai-title","aiTitle":"a\u001b[31mb\u0007c"}' \
    "$(printf '{"type":"custom-title","customTitle":"x\033[31my\007z"}')"
  [ "$(row_summary)" == "${BOLD}x[31myz${RESET}" ]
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

@test "mask_age: masks seconds age after first tab only" {
  run mi5_picker_mask_age < <(printf '%%1\t42s   working x title 10s\n%%2\t5m    done x x\n')
  [ "${lines[0]}" = $'%1\ts   working x title 10s' ]
  [ "${lines[1]}" = $'%2\t5m    done x x' ]
}
