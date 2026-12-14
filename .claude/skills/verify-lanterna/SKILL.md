---
name: verify-lanterna
description: Drive a real debug build of Lanterna (macOS menu-bar window switcher) and capture proof. Use to confirm a change to the Settings window, its tabs, or the switcher panel in the running app rather than only in tests, e.g. "the settings window looks dark", "check the Switchers tab".
---

# verify-lanterna

Lanterna is a menu-bar app (`LSUIElement`, no Dock icon). The user-facing surfaces are the status item `◈` with its menu, the Settings window (six toolbar tabs), and the floating switcher panel. This skill drives a **debug** build through the status menu with System Events and captures the window with `screencapture`.

Feature map: [`features/README.md`](features/README.md).

## Requirements

- macOS 26, Xcode or Command Line Tools (`swift`), run from the repo root.
- The terminal running the agent needs **Accessibility** (for System Events clicks) and **Screen Recording** (for `screencapture` to capture window contents). If either is missing, the clicks fail with error -1719/-25211 or the capture shows only the wallpaper; report that as the blocker instead of guessing.

## Launch

One command builds, launches, drives, captures, and tears down:

```bash
bash .claude/skills/verify-lanterna/drive-settings.sh Switchers
```

The argument is a toolbar button title: `General`, `Appearance`, `Switchers`, `Filter`, `Groups`, `Keyboard`. On success it prints the evidence directory.

What it does, for driving by hand:

1. `bash scripts/generate-version.sh --dev`, then `swift build --package-path . --triple arm64-apple-macosx26.0`.
2. Start `.build/debug/Lanterna --sample-count 3` in the background and record **its** PID. `--sample-count` lists fixture rows instead of real windows and skips the onboarding guide (`OnboardingNeed.isNeeded` in `Sources/Lanterna/Window/PermissionStatus.swift`).
   Fixture rows prove nothing about which windows are enumerated. For that, run `bash .claude/skills/verify-lanterna/drive-real-windows.sh` after a build: it launches without `--sample-count` and prints the enumeration summary lines. The debug binary then needs Accessibility itself (see `features/other-spaces.md` → Driving).
   For the switcher panel itself, run `bash .claude/skills/verify-lanterna/drive-panel.sh <ROWS>` after a build: it opens the filter panel over `<ROWS>` fixture rows and prints the panel's frame (see `features/panel-height.md`).
3. Ready = the status item exists: `osascript -e 'tell application "System Events" to tell (first process whose unix id is <PID>) to exists menu bar item 1 of menu bar 1'` returns `true`.

Isolation: a DEBUG build resolves `BuildKind.debug`, so it reads and writes `~/Library/Application Support/Lanterna/debug/config.json`, not the stable `Lanterna/config.json`. That debug slot is still the user's real file: do not change settings through the UI unless the check needs it, and if it does, copy the file aside first and put it back in Cleanup. The user's installed `/Applications/Lanterna.app` usually runs at the same time. Leave it running. Always address the debug process by `unix id`, never by name, because both processes are called `Lanterna`.

## Doctor

Run before driving, and whenever something looks off:

```bash
pgrep -fl Lanterna
```

- Exactly one `.build/debug/Lanterna` line = our instance. Zero = not launched. Two or more = a stale debug instance; stop the one you did not start only if you launched it in this session, otherwise ask.
- `/Applications/Lanterna.app/...` is the user's own copy: expected, never touch it.
- The status-item probe above must return `true`. For this unbundled binary, the status item is in **menu bar 1**, not menu bar 2.

## Drive

All through System Events, by stable titles (`Sources/Lanterna/UI/StatusMenu.swift`, `Sources/Lanterna/UI/SettingsWindow.swift`):

```applescript
tell application "System Events" to tell (first process whose unix id is <PID>)
  click menu bar item 1 of menu bar 1                               -- the "◈" status item
  click menu item "Settings…" of menu 1 of menu bar item 1 of menu bar 1
  click button "Switchers" of toolbar 1 of window "Lanterna Settings"
  get {position, size} of window "Lanterna Settings"
end tell
```

Allow about 0.5 s after opening the menu and 1.5 s after "Settings…" before the next click. No launch flag opens Settings; the status menu is the real user path, and the panel's `openSettings` key is the other one (see features).

## Evidence

- Location: `.build/verify-evidence/<YYYYMMDD-HHMMSS>/` (gitignored with `.build/`). It holds `<Tab>.png`, `geometry.txt`, `app.log`, and `build.log`.
- Capture: `screencapture -x -R x,y,w,h <file>` with the geometry System Events returned. Read the PNG back and judge it. A capture that exists is not a pass.
- Proof standard: reach the window through the status menu, not by constructing `SettingsWindow` in a test. Capture the tab after the click. For a visual claim, compare regions within the **same** capture (for example the toolbar band against the content body) so wallpaper, display, and lighting cancel out. If the check touched the debug config, diff it against the backup.

## Cleanup

- The helper stops only its own PID through an `EXIT` trap. By hand: `kill <PID>` with the PID you recorded. Never use `pkill`/`killall Lanterna`, which would kill the user's switcher.
- If you backed up `debug/config.json`, restore it.
- Never delete `.build/verify-evidence/`. Note that `swift package clean` removes it, so copy any proof you want to keep before running that.
- Confirm with `pgrep -fl .build/debug/Lanterna` (no output, exit 1).
