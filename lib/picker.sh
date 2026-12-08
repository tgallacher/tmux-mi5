#!/usr/bin/env bash
# fzf popup picker. Sourced by bin/mi5. Runs inside `tmux display-popup -E`.
#
# Sub-modes (first argument):
#   (none)               interactive fzf picker
#   --list               print fzf rows: pane_id<TAB>formatted row
#   --preview <pane_id>  print session summary for one pane
#   --kill <pane_id>     confirm on stdin, then kill the pane

mi5_picker_wait_key() {
  read -rsn1 || true
}

# Seconds -> short age: 42s, 5m, 2h, 3d.
mi5_picker_age() {
  local seconds=$1
  if ((seconds < 0)); then
    seconds=0
  fi
  if ((seconds < 60)); then
    printf '%ds' "$seconds"
  elif ((seconds < 3600)); then
    printf '%dm' $((seconds / 60))
  elif ((seconds < 86400)); then
    printf '%dh' $((seconds / 3600))
  else
    printf '%dd' $((seconds / 86400))
  fi
}

# Live "session:window.pane" for a pane id. Empty output if the pane is gone.
mi5_picker_pane_label() {
  tmux display -p -t "$1" '#{session_name}:#{window_index}.#{pane_index}' 2>/dev/null
}

mi5_picker_list() {
  if declare -F mi5_gc >/dev/null; then
    mi5_gc
  fi

  local now
  printf -v now '%(%s)T' -1

  local pane_id state result agent updated cwd marker label age
  # Fields are split on US (0x1f): tab IFS would drop empty fields.
  # Prefix a sort rank, sort (rank asc, updated desc), then drop the rank.
  mi5_state_list |
    awk -F '\t' -v OFS='\t' '
      {
        rank = 3
        if ($2 == "needs-input") rank = 1
        else if ($2 == "done") rank = 2
        print rank, $0
      }' |
    sort -t $'\t' -k1,1n -k6,6nr |
    cut -f2- |
    tr '\t' '\037' |
    while IFS=$'\037' read -r pane_id state result agent updated cwd; do
      marker=$state
      if [[ $state == "done" && $result == error ]]; then
        marker='done!'
      fi
      label=$(mi5_picker_pane_label "$pane_id")
      label=${label:-$pane_id}
      age=$(mi5_picker_age $((now - updated)))
      printf '%s\t%-11s %-8s %-18s %-30s %s\n' \
        "$pane_id" "$marker" "$agent" "$label" "${cwd/#"$HOME"/\~}" "$age"
    done
}

# Usage: mi5_picker_last_entry <file> <type>
# Prints the last transcript line of that type. grep filters first: files can be
# several MB.
mi5_picker_last_entry() {
  grep -F "{\"type\":\"$2\"" "$1" 2>/dev/null | tail -n 1
}

# Usage: mi5_picker_json_string <json line> <key>
# Prints the string value of key, with control characters removed.
# Titles are untrusted: no escape codes may pass through.
mi5_picker_json_string() {
  local re="\"$2\":\"(([^\"\\\\]|\\\\.)*)\"" value
  [[ $1 =~ $re ]] || return 0
  value=${BASH_REMATCH[1]}
  value=${value//\\\"/\"}
  value=${value//\\\\/\\}
  printf '%s' "${value//[[:cntrl:]]/}"
}

# Session summary from the agent transcript (JSONL). Last entry of each type wins.
mi5_picker_preview() {
  local pane_id=$1
  local state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/tmux-mi5
  local file key value transcript=''
  file=$state_dir/$(tmux display -p '#{pid}')-${pane_id#%}
  if [[ -r $file ]]; then
    while IFS='=' read -r key value; do
      [[ $key == transcript ]] && transcript=$value
    done <"$file"
  fi

  # Character counts need a UTF-8 locale.
  local LC_ALL=${LC_ALL:-} locale_name
  if [[ $(locale charmap 2>/dev/null) != UTF-8 ]]; then
    for locale_name in C.UTF-8 en_US.UTF-8; do
      if [[ $(LC_ALL=$locale_name locale charmap 2>/dev/null) == UTF-8 ]]; then
        LC_ALL=$locale_name
        break
      fi
    done
  fi

  local title='' pr='' line number repository
  if [[ -n $transcript && -r $transcript ]]; then
    line=$(mi5_picker_last_entry "$transcript" custom-title)
    title=$(mi5_picker_json_string "$line" customTitle)
    if [[ -z $title ]]; then
      line=$(mi5_picker_last_entry "$transcript" ai-title)
      title=$(mi5_picker_json_string "$line" aiTitle)
    fi

    line=$(mi5_picker_last_entry "$transcript" pr-link)
    repository=$(mi5_picker_json_string "$line" prRepository)
    if [[ $line =~ \"prNumber\":([0-9]+) ]]; then
      number=${BASH_REMATCH[1]}
      pr=$repository#$number
    fi
  fi

  if [[ -z $title && -z $pr ]]; then
    echo 'No summary'
    return 0
  fi

  # 320 visible characters in total. The PR line is never cut, so the title
  # gets what is left (minus 1 for the newline between the lines).
  local limit=320
  if [[ -n $pr ]]; then
    limit=$((limit - ${#pr} - 1))
  fi
  title=${title:0:limit > 0 ? limit : 0}

  if [[ -n $title ]]; then
    printf '\e[1m%s\e[0m\n' "$title"
  fi
  if [[ -n $pr ]]; then
    printf '\e[36m%s\e[0m\n' "$pr"
  fi
}

mi5_picker_kill() {
  local pane_id=$1 label answer=''
  label=$(mi5_picker_pane_label "$pane_id")
  label=${label:-$pane_id}
  printf 'Kill %s? [y/N] ' "$label" >&2
  read -rn1 answer || true
  printf '\n' >&2
  if [[ $answer == y || $answer == Y ]]; then
    tmux kill-pane -t "$pane_id"
  fi
}

mi5_picker_jump() {
  local pane_id=$1
  tmux switch-client -t "$pane_id"
  tmux select-window -t "$pane_id"
  tmux select-pane -t "$pane_id"
}

mi5_picker_interactive() {
  if ! command -v fzf >/dev/null; then
    echo 'tmux-mi5: fzf not found'
    mi5_picker_wait_key
    return 1
  fi

  local rows selected pane_id
  rows=$(mi5_picker_list)
  if [[ -z $rows ]]; then
    echo 'No agents running'
    mi5_picker_wait_key
    return 0
  fi

  # Live refresh: poll the list once per second; reload fzf only when it changed
  # (a reload redraws the screen, which shifts the cursor and typed text shade).
  # Seconds-age (`42s`, last column) is masked in the comparison so rows do not
  # reload every second; it refreshes on the next real change or minute tick.
  # ponytail: 1 s poll runs gc + list each tick; have state writers POST on change if cost shows.
  # ponytail: random port, no retry on collision.
  local port=$((RANDOM % 20000 + 20000)) refresher feed
  feed=$(mktemp)
  (
    last=$(sed -E 's/[0-9]+s$/s/' <<<"$rows")
    while sleep 1; do
      # GET probe: exits the loop once fzf is gone.
      curl -s "localhost:$port" >/dev/null || exit 0
      new=$(mi5_picker_list)
      key=$(sed -E 's/[0-9]+s$/s/' <<<"$new")
      [[ $key == "$last" ]] && continue
      last=$key
      printf '%s\n' "$new" >"$feed"
      curl -s -XPOST "localhost:$port" \
        -d "reload-sync(cat '$feed')" >/dev/null || exit 0
    done
  ) &
  refresher=$!
  # shellcheck disable=SC2064
  trap "kill $refresher 2>/dev/null; rm -f '$feed'" RETURN

  selected=$(
    printf '%s\n' "$rows" |
      fzf --delimiter=$'\t' --with-nth=2 --no-sort --ansi \
        --listen="$port" --track --id-nth=1 \
        --info=hidden \
        --header='enter: jump  ctrl-x: kill pane' \
        --preview="\"$MI5_BIN\" picker --preview {1}" \
        --preview-window=right:40%:wrap \
        --bind "ctrl-x:execute(\"$MI5_BIN\" picker --kill {1})+reload(\"$MI5_BIN\" picker --list)"
  ) || return 0

  pane_id=${selected%%$'\t'*}
  [[ -n $pane_id ]] && mi5_picker_jump "$pane_id"
  return 0
}

mi5_picker() {
  case ${1:-} in
    --list) mi5_picker_list ;;
    --preview) mi5_picker_preview "${2:?pane id required}" ;;
    --kill) mi5_picker_kill "${2:?pane id required}" ;;
    *) mi5_picker_interactive ;;
  esac
}
