# Configuration (tmux options)

| Option | Default | Purpose |
|--------|---------|---------|
| `@mi5_key_picker` | `G` | Picker key (after prefix) |
| `@mi5_notify` | `on` | Master notification switch |
| `@mi5_notify_states` | `needs-input,done` | States that notify |
| `@mi5_done_dim_after` | `4h` | Age at which a `done` row (Result success) is Old done: dimmed in the picker and left out of search. Integer plus `s`, `m`, `h` or `d`. Invalid value: `4h`. `0` turns the feature off |
| `@mi5_input_delay` | `3` | Seconds to wait before a `needs-input` notification. The notification is skipped if the state changed meanwhile (Claude auto mode fires `PermissionRequest` for calls it approves). `0` notifies at once. `done` is never delayed |
