# Switcher panel

The floating, non-activating list of windows in most-recently-used order, shown while the switcher modifier is held (default Cmd+Tab; Opt+Tab when the parallel switcher is on; Cmd+P opens it for filtering). Source: `Sources/Lanterna/UI/SwitcherPanel.swift`, `PanelPresenter.swift`.

## Sub-features

- Next/previous selection, commit on modifier release, cancel.
- Type-to-filter (with Migemo for Japanese).
- "Open settings" key from the panel.

## How to get to it (user POV)

Hold Cmd and press Tab.

## Driving it with System Events

`bash .claude/skills/verify-lanterna/drive-panel.sh <ROWS>` opens the filter panel (Cmd+P) over `<ROWS>` fixture rows, records its frame, captures every display and stops its own PID (see `panel-height.md`). The debug binary needs **Input Monitoring** (the hotkeys go through a CGEvent tap) and Accessibility; on this machine both were granted on 2026-10-23 and the drive worked.

Commit and switch are not driven: committing a fixture row has no real window behind it, and committing a real one moves the user's focus. The manual session on 2026-10-23 (`.build/verify-evidence/manual-check/app.log`) shows real `committed … / switched to …` lines from a human driving it.

## Gotchas

- With the installed `/Applications/Lanterna.app` running, Cmd+Tab and Cmd+P go to the user's copy, not the debug one. Quitting the user's copy is needed first, so ask before doing that.
- Hold Command with `key down command`; `keystroke … using command down` releases it too early and the app logs `turned away … Command was already up`.
- The panel is non-activating and floats; capture it with `screencapture -x` (full screen) rather than by window title.
