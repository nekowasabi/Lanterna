# Windows on other Spaces (Mission Control desktops)

Lists windows that sit on a Space no display is showing, so the switcher and its filter mode can reach every desktop. Status on `main` (2026-10-23): a display-mode control exists, but the enumeration returned only 1 of 14 windows on other desktops (Check 0). A planned on/off setting "list windows from every desktop" is not implemented yet; its checks are marked **planned** below and are the acceptance criteria for that work.

## How it works today (source)

- Enumeration: `WindowEnumerator.gather` reads each regular app's windows through Accessibility, `kAXWindowsAttribute` (`Sources/Lanterna/Window/ApplicationWindowReader.swift:288`). Nothing else adds rows, so a window that AX does not return can't appear under any setting.
- Space tagging happens after the read: `WindowServerSpaceLocator.reading` asks `CGSCopySpacesForWindows` per window id and compares with each display's current Space from `CGSCopyManagedDisplaySpaces` (`Sources/Lanterna/Window/SpaceLocator.swift:130`). Result: `WindowItem.isOnOtherSpace`, `isFullscreen`, `spaceGroup`.
- Display: `DisplayModes.otherSpace` (`show` default / `hide` / `separateAtBottom`, `Sources/Lanterna/Model/DisplayMode.swift`) decides where tagged rows go. With grouping by Space, `separateAtBottom` acts as `show` (`PanelLayout.swift:317`).
- Filter mode (Cmd+P, the `.filter` press) narrows the same full list (`PanelPresenter.swift:720`, `PanelKeyCommands.beginFiltering`). A row hidden by `hide` comes back when the query matches it.
- Measurement hook: every pass logs `WindowListSnapshot.summaryLine` to stderr (`WindowListStore.swift:104`): `listed N windows from M applications in X ms; K on other Spaces; skipped …; dropped …; Spaces unread`. The `on other Spaces` part appears only when K > 0.

## Settings surface

- Today: Switchers tab → main sub-tab (Cmd+Tab) → row "Windows on other spaces", picker `Show` / `Hide` / `Separate at bottom`. The parallel sub-tab has the same row with a follow-the-main option, plus a placement picker (`End of list` / `Within each group`). Config keys: `otherSpaceMode`, parallel `otherSpaceMode` / `otherSpacePlacement`.
- Row "Show windows of" (`All apps` / `Active app`) in the same section also limits what is listed. Use `All apps` for every check here. Both rows were captured on `main` in `.build/verify-evidence/20261023-140006/Switchers.png` (defaults: `All apps`, `Show`).

## How to get to it (user POV)

Put windows on two or more desktops (Mission Control → `+`), hold Cmd+Tab or press Cmd+P, and look for the windows from the other desktop. Settings: `◈` → "Settings…" → Switchers.

## Checks

Preparation (fixture, for all checks): create Desktop 2, open a TextEdit document saved as `lanterna-space-probe.txt` there, and return to Desktop 1. Its title is unique, so presence in the list is unambiguous. Also note one app that has windows **only** on Desktop 2 (TextEdit qualifies if no other TextEdit window is open).

### 0. Decisive check (run first, decides the implementation)

With `otherSpaceMode` = `show` and scope `All apps`, launch the debug build **without** `--sample-count` (see Driving) and read the first `listed …` line in `app.log`.

- `K ≥ 1` and the probe window is among them → other-desktop windows are already enumerated. The new feature reduces to a settings on/off over existing behavior (or wording of the existing picker).
- `K = 0`, or TextEdit falls into the windowless app rows → AX does not return the other-desktop window. The new feature needs a new enumeration source (for example window-server ids for every Space joined to AX elements), and the on/off has to gate that source, not only the display mode.

Record the line verbatim in the run notes either way. Besides stderr, each launch mirrors its lines to `~/Library/Application Support/Lanterna/Logs/<origin>/<timestamp>.jsonl` (`development` for a `.build/debug` run, `installed` for the app in /Applications); `rg -o "listed [0-9]+ windows[^\"]*" <file>` pulls the summary lines out.

Ground truth without a fixture: windows the user already has on other desktops work as well as the probe. This read-only JXA counts regular-app (Dock) windows by Space with the same window-server calls `WindowServerSpaceLocator` uses:

```bash
osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); ObjC.import("AppKit"); ObjC.bindFunction("CGSMainConnectionID", ["int", []]); ObjC.bindFunction("CGSCopyManagedDisplaySpaces", ["id", ["int"]]); ObjC.bindFunction("CGSCopySpacesForWindows", ["id", ["int", "int", "id"]]); const c = $.CGSMainConnectionID(); const disp = ObjC.deepUnwrap($.CGSCopyManagedDisplaySpaces(c)); const cur = new Set(disp.map(d => d["Current Space"].id64)); const apps = $.NSWorkspace.sharedWorkspace.runningApplications; const pids = ObjC.deepUnwrap(apps.valueForKey("processIdentifier")); const pol = ObjC.deepUnwrap(apps.valueForKey("activationPolicy")); const regular = new Set(pids.filter((p, i) => pol[i] === 0)); const w = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0|16, 0))).filter(x => x.kCGWindowLayer === 0 && x.kCGWindowAlpha > 0 && x.kCGWindowBounds.Width >= 100 && x.kCGWindowBounds.Height >= 100 && x.kCGWindowName && regular.has(x.kCGWindowOwnerPID)); const other = w.filter(x => { const s = ObjC.deepUnwrap($.CGSCopySpacesForWindows(c, 7, $([x.kCGWindowNumber]))) || []; return s.length > 0 && !s.some(v => cur.has(v)); }); `regularWindows=${w.length} onOtherSpace=${other.length}: ${other.map(x => x.kCGWindowOwnerName).join(", ")}`'
```

**Result 2026-10-23 on `main` (`bb861ba`): AX misses other-desktop windows.** Ground truth: 29 regular-app windows, 14 of them on other desktops (Firefox, Chrome ×2, Terminal, iTerm, WezTerm, CotEditor, Docker Desktop, …; 5 displays, the primary on its 10th desktop). Lanterna on real windows, Accessibility granted (nothing skipped): `listed 20 windows from 19 applications in 116.7 ms; 1 on other Spaces; dropped 6 elements without a window id` (evidence `.build/verify-evidence/20261023-140205-real/app.log`). So 13 of 14 are not enumerated: the planned feature needs a new enumeration source, not only a display setting. Check 1 step 2 is the acceptance check for it: `K` must reach the ground-truth `onOtherSpace` count. The `dropped 6` stayed constant, so this run gives no sign that AX sees those windows without an id.

Cause, measured with a prototype the same day: `kAXWindowsAttribute` omits windows on other Spaces, but `_AXUIElementCreateWithRemoteToken` over element ids 0..<1000 per app returned 11 of the 14 (20 to 170 ms per app; ids up to 20000 found nothing more). The 3 it never found were untitled helper windows (a 260×251 Terminal panel, a non-shareable Alter overlay, a 1947×458 Chrome popup) that AX does not expose and that are not switch targets. The ground-truth command therefore counts only titled windows (`kCGWindowName` non-empty, which needs Screen Recording); the acceptance check is `K` equal to that count, measured back to back with the Lanterna pass because the desktops change under you (the same filter read 8 an hour later). An app whose window has an empty CG title but a real AX title can make `K` exceed the count; read any surplus by app before calling it a failure.

### 1. Enumeration completeness (measurement)

1. Ground truth, read-only: count layer-0 windows per app across all Spaces.
   ```bash
   osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); const w = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0|16, 0))).filter(x => x.kCGWindowLayer === 0 && x.kCGWindowAlpha > 0 && x.kCGWindowBounds.Width >= 100 && x.kCGWindowBounds.Height >= 100); const off = w.filter(x => !x.kCGWindowIsOnscreen); `all=${w.length} offscreen=${off.length} apps=${[...new Set(off.map(x => x.kCGWindowOwnerName))].join(",")}`'
   ```
   Option `0|16` = all windows, excluding desktop elements. Off-screen includes minimized and hidden-app windows, so it is an upper bound, not an exact target. Titles (`kCGWindowName`) need Screen Recording.
2. Compare with the summary line: `N` (all rows) and `K` (other Spaces). Pass for the planned feature = every off-screen app from step 1 that has a normal window on another desktop is represented, and the probe window is counted in `K`.
3. Per desktop: repeat with the probe on Desktop 3 and on a second display's desktop if one is connected. Space ids differ per display (`SpaceLayout`).
4. Fullscreen: put an app in native fullscreen (its own Space). It must come back with `isFullscreen` (the `fullscreenMode` row), not double-counted as other-Space.
5. Timing: `X ms` with the planned setting on vs off, same desktop layout, three runs each. Reading more windows must not make a pass noticeably slower; record the median. A `skipped …` entry that appears only with the setting on is a regression.

### 2. Settings on/off (planned)

1. The new control appears where users look for it (expected: Switchers tab, next to "Windows on other spaces"), with a caption, and for the parallel switcher as follow-or-own like the other rows. Capture with `drive-settings.sh Switchers`.
2. Toggle on → `debug/config.json` gains the new key; toggle off → it returns to the default (absent if the default is off, like other keys). Back up and restore the config.
3. Live apply: toggling while the app runs changes the next `listed …` line without a relaunch (settings reach the presenter via `AppDelegateSettings`, line 207).
4. Interaction with "Windows on other spaces": the on/off decides whether other-desktop windows are gathered; the existing picker still decides where they go. Off + `Show` must equal today's behavior exactly (regression guard). On + `Hide` lists them only on a matching query.
5. Grouping by Space: with the setting on, every desktop's windows go under their own Space heading (`spaceGroup`), and none land under the current desktop's heading.
6. Config round-trip: an unknown/invalid value is reported like other keys (`AppConfigurationValues`), and the key survives save/load.

### 3. Switcher and filter mode (planned)

1. Cmd+P, type part of `lanterna-space-probe` → the probe row is listed even with `Hide`.
2. Commit on it → macOS switches to Desktop 2 and focuses the window (`WindowSwitcher`). Note: raising across Spaces depends on Mission Control's "When switching to an application, switch to a Space with open windows" setting; record its state.
3. Close the probe window on Desktop 2, reopen the panel → the row is gone (no stale row from the MRU store).

## Driving it with System Events

- Real windows need a launch without `--sample-count`, which `drive-settings.sh` always passes. Use `bash .claude/skills/verify-lanterna/drive-real-windows.sh` after a build: it launches on real windows, prints the `listed …` lines, stops its own PID, and leaves `.build/verify-evidence/<run>-real/app.log`.
- Prerequisite: the **debug binary itself** needs Accessibility (System Settings → Privacy & Security → Accessibility → add `.build/debug/Lanterna`). An unsigned rebuild can invalidate the grant. Without it, the onboarding guide opens instead of the list, and every app ends up in `skipped`.
- The installed `/Applications/Lanterna.app` keeps its own config and is unaffected; still never kill it.
- Switcher/filter captures (section 3) are `verified-unreachable` with this harness: the panel needs Input Monitoring for the debug binary and the installed app owns Cmd+Tab (see `switcher-panel.md`). Fallbacks, in order: the summary line; the unit seam `Tests/LanternaTests/WindowEnumeratorSpaceTests.swift` with `WindowEnumeratorFixtures.swift` and `SpaceLocating` fakes; `DisplayModes.sections` for the `.otherSpace` branch.

## Gotchas

- `CGWindowListCopyWindowInfo` with option 0 returned 433 layer-0 entries against 14 on screen on 2026-10-23 (35 apps). Most are helper or zero-size windows; never use the raw count as a target. The filtered probe in Check 1 still gave 54 off-screen windows, including agent apps (borders, Homerow, Alfred, Lanterna itself) that Lanterna never lists because it reads only Dock-visible apps (`RunningApplicationInfo.regularApplications`). Compare per regular app.
- Changing desktops while measuring moves "current Space", which flips `isOnOtherSpace` for every window. Stay on Desktop 1 during a pass.
- `Spaces unread` in the summary means the window server named no current Space; grouping and tagging have nothing to go on, so the pass proves nothing about this feature.
