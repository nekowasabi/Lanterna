# Settings window

A regular `NSWindow` titled "Lanterna Settings", 640 pt wide, with an `NSTabViewController` toolbar of six tabs. Every tab except Keyboard is one SwiftUI `Form` with `.formStyle(.grouped)`. Source: `Sources/Lanterna/UI/SettingsWindow.swift` and `Sources/Lanterna/UI/Settings*View.swift`.

## Sub-features

- Tabs: General, Appearance, Switchers, Filter, Groups, Keyboard (toolbar buttons with those titles).
- Reopening: "Settings…" closes the held window and opens a fresh one, so exactly one is ever up (`AppDelegate.openSettings`).
- Content background: every tab calls `settingsBackground()` (`Sources/Lanterna/UI/SettingsFormRow.swift`), which hides the Form background and paints `NSColor.underPageBackgroundColor`. The Keyboard sidebar uses `settingsSidebarBackground()`, the same gray plus 4% black.

### Checks for "the settings window turns dark" (reported 2026-10-23)

Observed: in Light appearance the content body under the white toolbar is a mid gray on every tab; the toolbar and text are normal. Reproduced on debug build `v0.10.0-33-gbb861ba`.

1. **Reproduce:** run `drive-settings.sh Switchers` with the system in Light mode. If the body under the toolbar is clearly darker than the toolbar band in the same PNG, the issue reproduces.
2. **Every tab:** repeat for `General`, `Appearance`, `Filter`, `Groups`, `Keyboard`. Expected while the cause stands: all six are gray (the Keyboard sidebar slightly darker). If only some tabs are gray, the shared helper is not the whole cause.
3. **Not the appearance setting:** the toolbar is white and the text is black, so the window's `NSAppearance` is Light. A Dark appearance would darken the toolbar too. In `~/Library/Application Support/Lanterna/debug/config.json`, `appearanceMode` absent or `system`/`light` while the body is gray rules out `SettingsWindow.appearance`.
4. **Cause A/B (decisive):** on a scratch branch, change `settingsBackground()` to return the view without `.background(Color(nsColor: .underPageBackgroundColor))` (keep or drop `scrollContentBackground(.hidden)` as a second variant), rebuild, rerun step 1. Pass = the body is as light as the default grouped form, close to the toolbar band. If it is still gray, the cause is elsewhere.
5. **Dark mode regression:** switch the system to Dark, rerun step 1 for the fix candidate, and check that body text remains readable and the grouped rows are still distinguishable from the background.
6. **Key and non-key:** capture once with the window key and once after clicking another app. The body tone must not depend on key state; it did not on 2026-10-23, where both were gray.

## How to get to it (user POV)

Click `◈` in the menu bar → "Settings…". Alternatively, press the panel's "Open settings" key while the switcher panel is showing (Keyboard tab → Navigation lists it).

## Driving it with System Events

`bash .claude/skills/verify-lanterna/drive-settings.sh <Tab>` → `.build/verify-evidence/<run>/<Tab>.png`. By hand: see `SKILL.md` → Drive. The window is addressed by its title `"Lanterna Settings"` and the tabs as `button "<Tab>" of toolbar 1`.

## Gotchas

- The window size depends on the main screen: content height is `min(600, visibleHeight - 80)`, so captures from different displays differ in height. Compare regions, not whole images.
- The background commit is `64ffa27` "Shade settings background like mock" (2026-09-30), upstream `peacock0803sz/Lanterna`. The gray may be intended by the upstream design, so confirm intent before you treat it as a regression.
- A transition from light to dark while the window stays open was **not** reproduced. The window opens already gray. If the report means it darkens at some moment, find that trigger first.
