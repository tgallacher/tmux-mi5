Status: resolved

# Picker search excludes state

## Problem Statement

The Picker's fuzzy search matches the State marker (`working`, `needs-input`, `done`, `done!`). When several sessions share a State, a query can match the State text instead of the session. Example: typing `dot` fuzzy-matches `done`, so every `done` session appears. This makes search less useful.

## Solution

Search ignores the State and age columns. Both stay visible, in the same position and alignment. All other visible columns stay searchable: session:window.pane label, cwd, and summary. A query such as `dot` matches only sessions whose other columns match.

## User Stories

1. As a Picker user, I want search to ignore the State marker, so that typing `dot` does not return every `done` session.
2. As a Picker user, I want search to ignore `needs-input`, so that a query like `need` or `input` does not return every waiting session.
3. As a Picker user, I want search to ignore `working`, so that a query like `work` matches my `work` directory and not every running session.
4. As a Picker user, I want search to ignore the `done!` error marker, so that error sessions are not matched by `done`.
5. As a Picker user, I want the State marker to stay visible in each row, so that I can still see which sessions need me.
6. As a Picker user, I want the row columns to stay aligned as today, so that the Picker is as readable as before.
7. As a Picker user, I want to search by cwd, so that I can find a session by its project directory.
8. As a Picker user, I want to search by session:window.pane label, so that I can find a session by its tmux location.
9. ~~As a Picker user, I want to search by agent name, so that I can find sessions of one agent.~~ (Dropped: the picker no longer has an agent column.)
10. As a Picker user, I want to search by summary text, so that I can find a session by its task or PR.
11. As a Picker user, I want search to ignore age, so that a query like `5m` does not match every row of that age. (Changed from "search by age" after implementation.)
12. As a Picker user, I want the sort order (needs-input, done, working; newest first) unchanged, so that my muscle memory still works.
13. As a Picker user, I want Enter to still jump to the selected pane, so that the Picker still does its job.
14. As a Picker user, I want ctrl-x to still kill the selected pane, so that this action still works after the change.
15. As a Picker user, I want live refresh to keep the cursor on the same session, so that updates do not disturb my selection.
16. As a maintainer, I want the match flags defined in one place, so that the production Picker and the test use the same flags.
17. As a maintainer, I want a test that fails if State becomes searchable again, so that this regression is caught.
18. As a maintainer, I want `docs/reference/picker.md` to describe which columns are searchable, so that behaviour is documented.

## Implementation Decisions

- The Picker row builder emits State as its own tab-separated field. Row shape: `pane id`, `age`, `state`, then the rest (label, cwd, summary).
- The pane id stays the first, hidden field. Enter and ctrl-x keep reading it as field 1.
- fzf shows fields 2 onward and matches only the rest (label, cwd, summary), not age or State. Flags: `--with-nth=2..`, `--nth=3..`, `--tabstop=1`.
- `--nth` indexes the fields after `--with-nth`, not the original fields. This was verified on fzf 0.74.5.
- `--tabstop=1` keeps today's column alignment, because rows are already space-padded. Interactive rendering is unverified and needs one manual check in the real Picker.
- The fzf match flags move into one shared definition, used by the interactive Picker and the test.
- Excluded State values include `done!` (done with result error).
- No change to row sort order, summary, live refresh, `--track`/`--id-nth`, or key bindings.
- Update only the search and row-layout text in `docs/reference/picker.md`. No new ADR. No `GLOSSARY.md` change.

## Testing Decisions

- A good test checks external behaviour: which rows a query returns. It does not check flag strings or internal structure.
- One seam: pipe `mi5_picker_list` output through `fzf --filter --exact` with the shared match flags. Use `--exact`, because fuzzy matching gives false hits (`done` is a fuzzy subsequence of `dot-files summary one`).
- Assert that `done` matches no row, and that `dot` matches only the `dot` row.
- Update the existing row-format tests in `test/picker.bats` for the new tab fields (age first, State second).
- Prior art: `test/picker.bats` already stubs `mi5_state_list` with a fixture and tests `mi5_picker_list` output.
- Not covered by tests: the interactive UI, rendering, and alignment. These stay a manual check, as `docs/reference/picker.md` and `.scratch/v1-verification` already state.

## Out of Scope

- Filtering the Picker by State. Tracked in `.scratch/picker-state-filter/`.
- Restricting search to chosen columns other than State.
- A new ADR or glossary term.
- Changes to the Picker's sort, summary, refresh, or kill behaviour.

## Further Notes

- Manual check after implementation: open the Picker and confirm that columns stay aligned and that `dot` no longer matches `done` rows.
