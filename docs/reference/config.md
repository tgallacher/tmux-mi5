# Configuration (tmux options)

| Option | Default | Purpose |
|--------|---------|---------|
| `@mi5_key_picker` | `g` | Picker key (after prefix) |
| `@mi5_notify` | `on` | Master notification switch |
| `@mi5_notify_states` | `needs-input,done` | States that notify |
| `@mi5_input_delay` | `3` | Seconds to wait before a `needs-input` notification. The notification is skipped if the state changed meanwhile (Claude auto mode fires `PermissionRequest` for calls it approves). `0` notifies at once. `done` is never delayed |
