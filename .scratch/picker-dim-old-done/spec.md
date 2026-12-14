Status: needs-triage

# Picker dims old done rows

## Problem Statement

A `done` session older than a few hours is unlikely to be needed. Today it looks the same as a fresh `done` session and matches search like any other row. Old rows add noise to the Picker list and to search results.

## Solution

Rows that are "Old done" show dimmed and stay out of search by default. A key includes them in search when wanted.

Old done: State is `done`, Result is success (not `done!`), and `age >= threshold`. Age is the value in the age column (`now - updated`, where `updated` is the last hook write). The default threshold is 4h.

## User Stories

1. As a Picker user, I want Old done rows dimmed, so that fresh sessions stand out.
2. As a Picker user, I want Old done rows still visible with an empty query, so that I can still jump to one.
3. As a Picker user, I want Old done rows to disappear while I type a query, so that search results show only likely sessions.
4. As a Picker user, I want a key (`ctrl-o`) that includes Old done rows in search, so that I can still find an old session by query.
5. As a Picker user, I want the toggle to start off each time the Picker opens, so that behaviour is predictable.
6. As a Picker user, I want the Picker header to show whether Old done rows are included in search, so that I know why a row is missing.
7. As a Picker user, I want `done!` (error) rows never dimmed or excluded, so that old failures stay visible.
8. As a Picker user, I want `needs-input` and `working` rows never dimmed or excluded, whatever their age.
9. As a Picker user, I want a row to dim within about 1 s of crossing the threshold while the Picker is open, so that the display stays correct.
10. As a Picker user, I want sort order unchanged (needs-input, done, other; `updated` descending), so that muscle memory still works.
11. As a Picker user, I want Enter (jump) and ctrl-x (kill) to work on dimmed rows, so that old rows stay usable.
12. As a tmux user, I want to set the threshold with `@mi5_done_dim_after`, so that I can tune it.
13. As a tmux user, I want `0` to disable dimming and the search rule, so that I can restore today's behaviour.
14. As a maintainer, I want a test that fails if Old done rows match search with the toggle off, so that regressions are caught.

## Implementation Decisions

- Option: `@mi5_done_dim_after`, read with `mi5_option`. Default `4h`.
- Value format: integer plus unit `s`, `m`, `h` or `d` (the units the age column shows). Invalid value falls back to `4h`. `0` disables the feature.
- Boundary: a row is old at `age >= threshold`.
- Only `done` with Result success qualifies. `done!` never qualifies.
- Display: whole row dimmed with ANSI dim (age, marker, label, cwd, summary). The Picker already runs fzf with ANSI colour for the summary.
- Sort: unchanged.
- Search: with the toggle off, Old done rows are excluded from matching. With an empty query they show. With a non-empty query they do not show. With the toggle on, they match like any row.
- Toggle: `ctrl-o`. Session-local, resets to off on open, not persisted. State shown in the fzf header.
- Live refresh: the change signature (the 1 s poll) includes the old flag per row. Age stays masked in the signature.
- Search mechanism: fzf `--nth` is the same for every row, so excluding rows needs a row-shape or reload approach. The implementer picks the simplest approach that works, and verifies it against fzf. Candidate approaches: (a) emit Old done rows with searchable text outside the `--nth` fields; (b) reload the list without Old done rows while a query is active, and with them when it is empty. Prefer (a) if it keeps the shared match flags in one place.
- Keep the shared match-flag definition from `picker-search-excludes-state`. Do not duplicate it.
- Add a GLOSSARY entry "Old done". Update `docs/reference/picker.md`, `docs/reference/config.md` and `README.md`. Do not fix unrelated doc drift (for example the stale `claude` column example), unless the edit touches those lines.
- No new ADR.

## Testing Decisions

- A good test checks external behaviour: which rows are flagged old, which rows a query returns. It does not check flag strings.
- Seam 1: `mi5_picker_list` with a stubbed `mi5_state_list` fixture (prior art: `test/picker.bats`). Cover: old flag at `age = threshold - 1`, `= threshold`, `> threshold`; `done!` never old; `needs-input` and `working` never old; threshold parsing (valid units, invalid value, `0`).
- Seam 2: `mi5_picker_list` output through `fzf --filter --exact` with the shared match flags. Assert an Old done row is not returned with the toggle off, and is returned with the toggle on. Skip when fzf is missing.
- Dimming: assert the ANSI dim sequence appears on Old done rows only.
- Not covered by tests: interactive rendering, the `ctrl-o` binding, live refresh across the threshold, header text. These need one manual check in the real Picker (add to `.scratch/v1-verification`).

## Out of Scope

- Hiding Old done rows from the list.
- Filtering the Picker by State (`.scratch/picker-state-filter/`).
- Auto-killing or garbage-collecting old state files (`mi5_gc`).
- Per-state thresholds, or a threshold for `needs-input` or `working` rows.
- Persisting the toggle across Picker opens.

## Further Notes

- Decisions came from a design interview on 2026-12-14. Q1 chose dim over hide. Q5 chose "search excludes old rows" over "search matches them".
- Manual check after implementation: open the Picker with a fixture containing `done` rows at 3h and 5h. Confirm the 5h row is dimmed, disappears on typing, reappears after `ctrl-o`, and the header shows the state.
