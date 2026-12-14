#!/usr/bin/env bash
# fzf popup picker. Sourced by bin/mi5. Runs inside `tmux display-popup -E`.
#
# Sub-modes (first argument):
#   (none)               interactive fzf picker
#   --list               print fzf rows: pane_id<TAB>formatted row
#   --kill <pane_id>     confirm on stdin, then kill the pane
#   --toggle-old <file>  flip the Old done search toggle, print fzf actions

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

# Usage: mi5_picker_dim_after
# Prints the Old done threshold in seconds. Option @mi5_done_dim_after: integer
# plus unit s, m, h or d. Invalid value: 4h. 0: feature off.
mi5_picker_dim_after() {
  local value n
  value=$(mi5_option done_dim_after 4h)
  if [[ $value == 0 ]]; then
    printf 0
    return
  fi
  [[ $value =~ ^([0-9]+)([smhd])$ ]] || value=4h
  [[ $value =~ ^([0-9]+)([smhd])$ ]]
  n=$((10#${BASH_REMATCH[1]}))
  case ${BASH_REMATCH[2]} in
    s) printf '%d' "$n" ;;
    m) printf '%d' $((n * 60)) ;;
    h) printf '%d' $((n * 3600)) ;;
    d) printf '%d' $((n * 86400)) ;;
  esac
}

# Live "session:window.pane" for a pane id. Empty output if the pane is gone.
mi5_picker_pane_label() {
  tmux display -p -t "$1" '#{session_name}:#{window_index}.#{pane_index}' 2>/dev/null
}

# Usage: mi5_picker_pad <value> <width>
# Prints value right-padded with spaces to width characters, not bytes.
# Needs a UTF-8 locale (set by the caller).
mi5_picker_pad() {
  printf '%s%*s' "$1" $(($2 - ${#1})) ''
}

# Usage: mi5_picker_short_cwd <cwd>
# Last 2 path segments, "…/" prefix when cut (~ counts as a segment). Capped at
# 24 characters, cut from the left so the tail stays. Empty input: "no cwd".
# Needs a UTF-8 locale (set by the caller).
mi5_picker_short_cwd() {
  local path=$1 max=24 trimmed
  local -a seg
  if [[ -z $path ]]; then
    printf 'no cwd'
    return
  fi
  trimmed=${path#/}
  trimmed=${trimmed%/}
  IFS=/ read -ra seg <<<"$trimmed"
  if ((${#seg[@]} > 2)); then
    path="…/${seg[-2]}/${seg[-1]}"
  fi
  if ((${#path} > max)); then
    path="…${path: -$((max - 1))}"
  fi
  printf '%s' "$path"
}

mi5_picker_list() {
  if declare -F mi5_gc >/dev/null; then
    mi5_gc
  fi

  local now
  printf -v now '%(%s)T' -1

  # Character counts in the summary need a UTF-8 locale.
  local LC_ALL=${LC_ALL:-} locale_name
  if [[ $(locale charmap 2>/dev/null) != UTF-8 ]]; then
    for locale_name in C.UTF-8 en_US.UTF-8; do
      if [[ $(LC_ALL=$locale_name locale charmap 2>/dev/null) == UTF-8 ]]; then
        LC_ALL=$locale_name
        break
      fi
    done
  fi

  local pane_id state result updated cwd transcript marker label age
  local dim_after
  dim_after=$(mi5_picker_dim_after)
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
    {
      local -a ids=() ages=() markers=() labels=() cwds=() summaries=() olds=()
      local w_label=0 w_cwd=0 i
      while IFS=$'\037' read -r pane_id state result _ updated cwd transcript; do
        marker=$state
        if [[ $state == "done" && $result == error ]]; then
          marker='done!'
        fi
        label=$(mi5_picker_pane_label "$pane_id")
        label=${label:-$pane_id}
        age=$(mi5_picker_age $((now - updated)))
        cwd=${cwd/#"$HOME"/\~}
        cwd=$(mi5_picker_short_cwd "$cwd")
        # Old done: success `done` at or past the threshold (0 = off).
        if ((dim_after > 0 && now - updated >= dim_after)) &&
          [[ $state == done && $result != error ]]; then
          olds+=(1)
        else
          olds+=(0)
        fi
        ids+=("$pane_id")
        ages+=("$age")
        markers+=("$marker")
        labels+=("$label")
        cwds+=("$cwd")
        summaries+=("$(mi5_picker_summary "$transcript")")
        ((${#label} > w_label)) && w_label=${#label}
        ((${#cwd} > w_cwd)) && w_cwd=${#cwd}
      done
      # Pad by characters (printf pads by bytes). Summary is last, unpadded.
      local dim=$'\e[2m' reset=$'\e[0m' summary
      # Toggle on (flag file exists): no dim. The row shape stays the same.
      if [[ -e ${MI5_PICKER_SHOW_OLD_FILE:-} ]]; then
        dim=''
      fi
      for i in "${!ids[@]}"; do
        # Tabs split age and state into their own fzf fields (state is not
        # searched). --tabstop=1 renders each tab as one space.
        if ((olds[i])); then
          # Old done: the rest sits in field 4, outside the default --nth, so
          # search skips it until ctrl-o widens --nth. The extra tab takes one
          # column, so the state pads to 10 to keep the columns aligned.
          # Dim the whole row; re-dim after each reset in the summary.
          summary=${summaries[i]//"$reset"/"$reset$dim"}
          printf '%s\t%s%-4s \t%-10s\t\t' "${ids[i]}" "$dim" "${ages[i]}" "${markers[i]}"
          mi5_picker_pad "${labels[i]}" "$w_label"
          printf ' '
          mi5_picker_pad "${cwds[i]}" "$w_cwd"
          printf ' %s%s\n' "$summary" "${dim:+$reset}"
          continue
        fi
        printf '%s\t%-4s \t%-11s\t' "${ids[i]}" "${ages[i]}" "${markers[i]}"
        mi5_picker_pad "${labels[i]}" "$w_label"
        printf ' '
        mi5_picker_pad "${cwds[i]}" "$w_cwd"
        printf ' %s\n' "${summaries[i]}"
      done
    }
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

# Usage: mi5_picker_summary <transcript_path>
# One-line session summary from the agent transcript (JSONL). Last entry of
# each type wins. Needs a UTF-8 locale for character counts (set by the caller).
mi5_picker_summary() {
  local transcript=${1:-}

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
    printf 'No summary'
    return 0
  fi

  # 320 visible characters in total. The PR is never cut, so the title gets
  # what is left (minus 2 for the separator).
  local limit=320
  if [[ -n $pr ]]; then
    limit=$((limit - ${#pr} - 2))
  fi
  title=${title:0:limit > 0 ? limit : 0}

  if [[ -n $title ]]; then
    printf '\e[1m%s\e[0m' "$title"
  fi
  if [[ -n $title && -n $pr ]]; then
    printf '  '
  fi
  if [[ -n $pr ]]; then
    printf '\e[36m%s\e[0m' "$pr"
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

# Mask a seconds-age right after the first tab of each row: `%1<TAB>42s ` -> `%1<TAB>s `.
mi5_picker_mask_age() { sed -E $'s/^([^\t]*\t(\e\\[2m)?)[0-9]+s /\\1s /'; }

# fzf row/match flags, shared with the tests. Fields: 1 pane id (hidden),
# 2 age, 3 state, 4 rest. Show 2.., match only the rest (not age, not state).
# --nth indexes the fields after --with-nth: 1 age, 2 state, 3 rest. Old done
# rows keep the rest in field 4, so --nth=3 skips them and 3..4 includes them.
MI5_PICKER_NTH_OFF=3
MI5_PICKER_NTH_ON=3..4
MI5_PICKER_MATCH_FLAGS=(--delimiter=$'\t' --with-nth=2.. --nth="$MI5_PICKER_NTH_OFF" --tabstop=1)

MI5_PICKER_HEADER='esc: exit | enter: jump | ctrl-x: kill pane | ctrl-o: include old sessions'

# Usage: mi5_picker_toggle_old <flag_file>
# Flips the toggle (file present = on) and prints the fzf actions that apply it.
mi5_picker_toggle_old() {
  if [[ -e $1 ]]; then
    rm -f "$1"
    printf 'change-nth(%s)+change-header(%s: off)' "$MI5_PICKER_NTH_OFF" "$MI5_PICKER_HEADER"
  else
    : >"$1"
    printf 'change-nth(%s)+change-header(%s: on)' "$MI5_PICKER_NTH_ON" "$MI5_PICKER_HEADER"
  fi
  # Reload so the list re-reads the flag: on = old rows not dimmed.
  # MI5_PICKER_SHOW_OLD_FILE reaches this reload through fzf's environment.
  printf '+reload-sync("%s" picker --list)' "$MI5_BIN"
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
  # Seconds-age (`42s`, first column after the pane id) is masked in the comparison so rows do not
  # reload every second; it refreshes on the next real change or minute tick.
  # ponytail: 1 s poll runs gc + list each tick; have state writers POST on change if cost shows.
  # ponytail: random port, no retry on collision.
  local port=$((RANDOM % 20000 + 20000)) refresher feed toggle
  feed=$(mktemp)
  toggle=$(mktemp -u)
  # Read by mi5_picker_list (refresher, ctrl-x reload, ctrl-o reload).
  export MI5_PICKER_SHOW_OLD_FILE=$toggle
  (
    last=$(mi5_picker_mask_age <<<"$rows")
    while sleep 1; do
      # GET probe: exits the loop once fzf is gone.
      curl -s "localhost:$port" >/dev/null || exit 0
      new=$(mi5_picker_list)
      key=$(mi5_picker_mask_age <<<"$new")
      [[ $key == "$last" ]] && continue
      last=$key
      printf '%s\n' "$new" >"$feed"
      curl -s -XPOST "localhost:$port" \
        -d "reload-sync(cat '$feed')" >/dev/null || exit 0
    done
  ) &
  refresher=$!
  # shellcheck disable=SC2064
  trap "kill $refresher 2>/dev/null; rm -f '$feed' '$toggle'" RETURN

  selected=$(
    printf '%s\n' "$rows" |
      fzf "${MI5_PICKER_MATCH_FLAGS[@]}" --no-sort --ansi \
        --listen="$port" --track --id-nth=1 \
        --info=hidden \
        --header="$MI5_PICKER_HEADER: off" \
        --bind "ctrl-o:transform(\"$MI5_BIN\" picker --toggle-old '$toggle')" \
        --bind "ctrl-x:execute(\"$MI5_BIN\" picker --kill {1})+reload(\"$MI5_BIN\" picker --list)"
  ) || return 0

  pane_id=${selected%%$'\t'*}
  [[ -n $pane_id ]] && mi5_picker_jump "$pane_id"
  return 0
}

mi5_picker() {
  case ${1:-} in
    --list) mi5_picker_list ;;
    --kill) mi5_picker_kill "${2:?pane id required}" ;;
    --toggle-old) mi5_picker_toggle_old "${2:?flag file required}" ;;
    *) mi5_picker_interactive ;;
  esac
}
