# Popup picker

## Behaviour

- `prefix + G` opens `tmux display-popup` running fzf. It always opens, even with zero or one agent.
- Scope: all agent panes, all sessions. No scope toggle.
- Enter: jump (`switch-client`, `select-window`, `select-pane`).
- Kill pane: `ctrl-x`, active only inside the picker. It asks `Kill <session:window.pane>? [y/N]` first (fzf `execute` runs `mi5 picker --kill`, which reads one key). Only `y` kills. Then the list reloads.
- Sort: `needs-input`, then `done`, then `working`.
- Old done: a row with State `done`, Result success and `age >= @mi5_done_dim_after` (default `4h`, `0` off). `done!`, `needs-input` and `working` never qualify. See "Old done rows".
- `ctrl-o`: include Old done rows in search. Session-local, off at every open, not persisted. The header ends `: off` or `: on`.
- Empty list: popup shows `No agents running` and closes on any key.
- Not included: clear-state action, quick reply, scope toggle.

## Row

One line (changed 2026-12-11: agent column dropped, cwd shortened; 2026-12-08): age, state, session:window.pane, cwd, summary. No preview window. The summary moved into the row as the last column. No `capture-pane`.

- Fields (tab-separated): pane id (hidden), age, state, rest (session:window.pane, cwd, summary). fzf flags: `--with-nth=2.. --nth=3 --tabstop=1` (`MI5_PICKER_MATCH_FLAGS` in `lib/picker.sh`).
- Search: matches session:window.pane, cwd, summary. Ignores age and state (`working`, `needs-input`, `done`, `done!`), so `dot` does not match every `done` row. Age and state stay visible.
- Age: first column, width 4, left-aligned (`%-4s`). Two spaces separate age from state.
- Cwd: from the state file, `$HOME` shown as `~`. Last 2 path segments (`~` counts as one), prefix `…/` when cut: `~/Code/tgallacher/tmux-mi6/main` shows as `…/tmux-mi6/main`. Capped at 24 characters, cut from the left (tail kept, leading `…`). Empty cwd shows `no cwd`. Search matches the shown text only: fzf cannot search a hidden field.
- State: fixed width. session:window.pane, cwd: pad to the longest value in the list (counted in characters). The summary column always lines up.
- Summary: last column, so a long summary never pushes other columns out.
- One line: a row never contains a newline. Title and PR sit on the same line, separated by two spaces. fzf does not wrap rows (default). The terminal width clips the rest.

## Old done rows

- Display: the whole row is dimmed (`\e[2m`). Summary resets (`\e[0m`) re-apply the dim. Sort is unchanged. Enter and `ctrl-x` work as on any row.
- Toggle on: the rows are not dimmed. `ctrl-o` also reloads the list. `mi5_picker_list` checks the flag file named in `MI5_PICKER_SHOW_OLD_FILE` (exported by the picker, inherited by the refresh loop and fzf reloads). The row shape stays the same.
- Search: with an empty query they show. With the toggle off, a query never matches them. With the toggle on, they match like any row.
- Mechanism: an Old done row has an extra tab, so its session:window.pane, cwd and summary sit in field 4. Normal rows have them in field 3. The default `--nth=3` skips field 4. `ctrl-o` runs `mi5 picker --toggle-old <flag file>` (fzf `transform`), which flips the flag file and prints `change-nth(3..4)` or `change-nth(3)` plus the new header. `MI5_PICKER_NTH_OFF` and `MI5_PICKER_NTH_ON` in `lib/picker.sh` hold the values.
- The state column is one character narrower on Old done rows (10, not 11) to offset the extra tab.
- Live refresh: the dim code is part of the row, so a row that crosses the threshold changes the list and reloads within 1 s. The mask (`mi5_picker_mask_age`) accepts the dim code before the age.
- A reload keeps the current `--nth`: it is a fzf setting, not a row property.

## Summary

- Source: transcript file from state key `transcript`. Read when the list is built (`--list`), so it is current on every open and reload.
- Use the last entry of each type (see `claude-hooks.md`).
- Title: `custom-title` `customTitle`, else `ai-title` `aiTitle`. Bold (`\e[1m`).
- PR: `pr-link` as `<prRepository>#<prNumber>` (example `supabase/postgres#2763`). Cyan (`\e[36m`). Shown only if set. A `pr-link` does not mean the agent run made the PR (review runs write one too), so the title stays.
- Either part can show without the other.
- fzf needs `--ansi` to render the colour in rows.
- Limit: 320 visible characters for the whole summary (escape codes not counted; the two-space separator counts). Cut the title to fit. The PR is not cut.
- Fallback: `No summary` when the transcript key is empty, the file is missing or unreadable, or there is no title and no PR. This covers non-Claude agents.
- Parser: bash regex, no jq. Only `\"` and `\\` are unescaped. Other JSON escapes show as literal text.
- Example (summary column shown; `(bold)` and `(cyan)` mark colour):

```
5m    needs-input  claude   main:2.1   ~/Code/postgres   PostgreSQL logrotate 90-day retention  supabase/postgres#2763
                                                          (bold)                                 (cyan)
```

## Live refresh

Rows update while the picker is open.

- Mechanism: fzf `--listen=<port>` (HTTP API, fzf 0.36+). A background loop in `mi5_picker_interactive` posts a reload to `localhost:<port>` every 1 s with `curl -XPOST`.
- `reload-sync` (fzf 0.41+) keeps the old rows on screen until the new list is complete. Plain `reload` blanks the list while `--list` runs. That flashed every second.
- fzf shows a spinner in the info line during each reload and the terminal cursor jumps to it. `--info=hidden` removes the spinner (and the match count).
- Change-only (2026-12-08): the loop builds the list itself each tick. It posts `reload-sync(cat <tmpfile>)` only if the list differs from the last one. Any reload redraws and shifts the cursor and typed-text shade, so unchanged ticks post nothing.
  - Seconds-age (`42s`) is masked in the comparison. It updates on the next real change or minute tick.
  - The mask (`mi5_picker_mask_age`) rewrites only the age right after the first tab. A summary ending in digits+`s` stays unchanged.
- A GET probe each tick ends the loop when fzf is gone. The loop also exits when `curl` fails. A `RETURN` trap kills it too.
- `--track` (fzf 0.34+) with `--id-nth=1` (pane id; the age column changes every reload) keeps the cursor on the same pane when rows re-sort.
- Port: random in 20000-39999. No retry on collision. See `.scratch/picker-hardening`.
- The `ctrl-x` bind is unchanged. No reload should fire while the `[y/N]` prompt is open: it runs in `execute`, which blocks fzf. Unverified. See `.scratch/picker-hardening`.

## Ceiling and upgrade path

- The 1 s poll runs `mi5 picker --list` (includes `gc`) every second.
- Upgrade path: state-file writers post to the port on change. Do this only if the cost shows.

## Accepted behaviour

- An empty list at open shows `No agents running` and exits.
- Agents that appear later do not open the picker.
