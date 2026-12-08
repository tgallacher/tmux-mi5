#!/usr/bin/env bats
# Tests for lib/notify.sh. A stub osascript in BATS_TEST_TMPDIR records its
# argv, one argument per line. The real osascript is never run.
# The call is backgrounded, so tests poll for the record file.

setup() {
  STUB_DIR="$BATS_TEST_TMPDIR/bin"
  RECORD="$BATS_TEST_TMPDIR/argv"
  mkdir -p "$STUB_DIR"
  cat >"$STUB_DIR/osascript" <<'STUB'
#!/usr/bin/env bash
# Write to a temp file, then rename, so the test never reads a partial file.
printf '%s\n' "$@" >"$MI5_STUB_RECORD.tmp"
mv "$MI5_STUB_RECORD.tmp" "$MI5_STUB_RECORD"
exit "${MI5_STUB_EXIT:-0}"
STUB
  chmod +x "$STUB_DIR/osascript"
  export MI5_STUB_RECORD="$RECORD"
  export PATH="$STUB_DIR:$PATH"
  # shellcheck source=../lib/notify.sh
  source "$BATS_TEST_DIRNAME/../lib/notify.sh"
}

wait_for_record() {
  local _
  for _ in $(seq 1 50); do
    [[ -f $RECORD ]] && return 0
    sleep 0.1
  done
  return 1
}

@test "calls osascript with -e and the display notification script" {
  mi5_notify "T" "B"
  wait_for_record
  [ "$(sed -n 1p "$RECORD")" = "-e" ]
  [ "$(sed -n 2p "$RECORD")" = 'display notification "B" with title "T"' ]
  [ "$(wc -l <"$RECORD")" -eq 2 ]
}

@test "escapes double quote and backslash" {
  mi5_notify 'a"b\c' 'x" with title "pwned'
  wait_for_record
  [ "$(sed -n 2p "$RECORD")" = \
    'display notification "x\" with title \"pwned" with title "a\"b\\c"' ]
}

@test "strips control characters" {
  mi5_notify $'T\e[1m\a' $'B\nC\r'
  wait_for_record
  [ "$(sed -n 2p "$RECORD")" = 'display notification "BC" with title "T[1m"' ]
  [ "$(wc -l <"$RECORD")" -eq 2 ]
}

# The lib uses only shell builtins besides osascript, so an empty directory
# as PATH hides the real /usr/bin/osascript without needing symlinks.
@test "returns 0 with no output when osascript is missing" {
  mkdir "$BATS_TEST_TMPDIR/empty"
  local saved_path=$PATH
  PATH="$BATS_TEST_TMPDIR/empty"
  run mi5_notify "T" "B"
  PATH=$saved_path
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$RECORD" ]
}

@test "returns 0 with no output when osascript fails" {
  export MI5_STUB_EXIT=1
  run mi5_notify "T" "B"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  wait_for_record
}
