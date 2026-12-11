Status: resolved

# Picker cwd column

## Problem Statement

The Picker shows the full cwd, padded to the longest value in the list. A deep path pushes the summary column far right.

## Solution

Show the last 2 path segments, capped at 24 characters.

## Decisions

- Source: the cwd in the state file (the directory where the agent run started), not live `#{pane_current_path}`.
- `$HOME` shows as `~`. `~` counts as a path segment.
- Keep the last 2 segments. When segments were cut, prefix `…/`. `~/Code/tgallacher/tmux-mi6/main` shows as `…/tmux-mi6/main`. `~/proj` and `/srv/x` stay whole.
- Cap: 24 characters. A longer result is cut from the left, keeping the tail, with a leading `…`. The column pads to the longest value, up to the cap.
- Empty cwd shows `no cwd`.
- Position unchanged: after `session:window.pane`, before the summary. `--nth` flags unchanged.
- Search matches the shown text only.

## Out of Scope

- Searching the full path. fzf 0.74.5 cannot search a field that `--with-nth` hides (`--nth` indexes the transformed line), and concealing text with ANSI does not work (fzf does not emit SGR 8). Possible later route: `--disabled` plus `change:reload` filtering raw rows. It touches live refresh and `--track`, so it needs its own issue.

## Testing

- `test/picker.bats`: shortening, left cut at 24 characters, `no cwd`, column alignment with a long and a multibyte cwd.
- Manual: open the Picker and confirm that columns stay aligned.
