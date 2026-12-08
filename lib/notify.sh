#!/usr/bin/env bash
# Desktop notifications. Sourced by bin/mi5. Bash 4+.
#
# Public: mi5_notify <title> <body>
#   Shows a macOS notification through osascript.
#   Always returns 0. Prints nothing. osascript runs in the background,
#   so the caller never waits for it. Does nothing if osascript is missing.

mi5_notify() {
  local title=${1-} body=${2-}

  command -v osascript >/dev/null 2>&1 || return 0

  # Remove control characters (ESC, BEL, CR, LF, tab, ...).
  title=${title//[[:cntrl:]]/}
  body=${body//[[:cntrl:]]/}

  # Escape for an AppleScript string literal. Backslash first.
  title=${title//\\/\\\\}
  title=${title//\"/\\\"}
  body=${body//\\/\\\\}
  body=${body//\"/\\\"}

  osascript -e "display notification \"$body\" with title \"$title\"" \
    </dev/null >/dev/null 2>&1 &
  return 0
}
