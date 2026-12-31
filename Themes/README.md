# Themes

Each page here draws the whole window. `ThemeWindow.swift` loads it from the app bundle; pages never use the network and
share one script, `panels.js`. A theme's file name is its `WindowDesign` value.

The page sends `webkit.messageHandlers.wms.postMessage({action})`:

- `ready`, with `width` and `height` in points, once fonts and images are decoded. The window appears then.
- `run`, `cancel`, `test`, `history`, `settings`, `about`, `close`, `minimize`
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

## History, Settings and About

`panels.js` builds these screens and handles every control; the page's CSS decides how they look. The page supplies an empty
`<div id="panels">`, puts `data-a="test"`, `history`, `settings` and `about` on its nav buttons, and loads `panels.js` last.
`ThemePanels.swift` sends the words and values through `wmsPanels.update(state)`, and the script sends back
`{action: 'set', key, value}`, `clearHistory` and `openProject`.

`<html data-screen>` holds the current screen, and a `wms-screen` event fires when it changes. Away from the test, a page hides
its test controls and stops drawing. `wms.update` still arrives, so the test is up to date when it shows again.
