#!/usr/bin/env bash
# fzf popup picker. Sourced by bin/mi5. Runs inside `tmux display-popup -E`.
#
# Sub-modes (first argument):
#   (none)               interactive fzf picker
#   --list               print fzf rows: pane_id<TAB>formatted row
#   --preview <pane_id>  print metadata for one pane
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

mi5_picker_preview() {
  local pane_id=$1
  local state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/tmux-mi5
  local server_pid file
  server_pid=$(tmux display -p '#{pid}')
  file=$state_dir/${server_pid}-${pane_id#%}

  local state='' result='' error='' agent='' updated='' cwd='' key value
  if [[ -r $file ]]; then
    while IFS='=' read -r key value; do
      case $key in
        state) state=$value ;;
        result) result=$value ;;
        error) error=$value ;;
        agent) agent=$value ;;
        updated) updated=$value ;;
        cwd) cwd=$value ;;
      esac
    done <"$file"
  else
    local row_pane
    # Tab is IFS whitespace and would collapse empty fields; use US (0x1f).
    while IFS=$'\037' read -r row_pane state result agent updated cwd; do
      [[ $row_pane == "$pane_id" ]] && break
    done < <(mi5_state_list | tr '\t' '\037')
  fi

  local updated_iso=''
  if [[ $updated =~ ^[0-9]+$ ]]; then
    updated_iso=$(TZ=UTC printf '%(%Y-%m-%dT%H:%M:%SZ)T' "$updated")
  else
    updated_iso=$updated
  fi

  printf 'pane:     %s\n' "$pane_id"
  printf 'state:    %s\n' "$state"
  printf 'result:   %s\n' "${result:--}"
  if [[ -n $error ]]; then
    printf 'error:    %s\n' "$error"
  fi
  printf 'agent:    %s\n' "$agent"
  printf 'cwd:      %s\n' "$cwd"
  printf 'updated:  %s\n' "$updated_iso"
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

  selected=$(
    printf '%s\n' "$rows" |
      fzf --delimiter=$'\t' --with-nth=2 --no-sort --ansi \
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
