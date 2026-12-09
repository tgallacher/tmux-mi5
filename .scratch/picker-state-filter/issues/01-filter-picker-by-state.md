Status: needs-triage

# Filter the Picker by State

## Problem

Once search ignores the State column (see `.scratch/picker-search-excludes-state/spec.md`), a user cannot narrow the Picker to one State on purpose. For example, "show only `needs-input` sessions".

## Idea

Add a deliberate way to filter by State. Options to evaluate:

- A keybind that cycles or toggles a State filter.
- A query syntax that targets the State field.

## Notes

- Split from the search-excludes-state grilling. Out of scope there.
- The State field is its own tab-separated field after that change, which makes a field-targeted filter possible.
- `done!` (done with result error) needs a decision: part of `done`, or separate.
