# Themes

Each page here draws the whole Speed Test window. `ThemeWindow.swift` loads it from the app bundle; pages are
self-contained and never use the network. A theme's file name is its `WindowDesign` value.

The page sends `webkit.messageHandlers.wms.postMessage({action})`:

- `ready`, with `width` and `height` in points, once fonts and images are decoded. The window appears then.
- `run`, `cancel`, `history`, `settings`, `about`, `close`, `minimize`
- `drag`, on mousedown over any part of the window that isn't a control

The app calls `wms.update(state)` whenever something changes, up to many times a second:

| Field | Value |
|---|---|
| `phase` | `ready`, `latency`, `download`, `upload` or `done` |
| `fraction` | 0 to 1 through the current phase |
| `ping`, `jitter`, `download`, `upload` | Numbers, or null until measured |
| `downloadTrace`, `uploadTrace` | Every speed so far in this test, as `[fraction, Mbps]` pairs |
| `note` | What to show at rest: how long a test takes and how much data it can use |
| `phaseSeconds` | How long the download phase lasts, and the upload phase the same |
| `server` | Shown as "Tested with ..." |
| `error` | Null, or a message to show when a test failed (phase is `ready`) |

There is a 1.5 second pause between phases, when no updates arrive. A download or upload phase takes `phaseSeconds`.
Reopening the window mid-test or after a test sends the current state first, so any state can arrive at any time.
