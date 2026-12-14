# Panel height (visible row count)

How tall the switcher panel grows before its list scrolls. Status on `main` (`bb861ba`, 2026-10-23): a fixed cap, not a setting. A planned setting "how many rows the panel shows" is not implemented yet; its checks are marked **planned** below and are the acceptance criteria for that work.

## How it works today (source)

- `PanelMetrics` (`Sources/Lanterna/UI/PanelMetrics.swift`): `rowHeight` 36 pt at the standard text size (31 / 33 / 36 / 40 / 45 pt across the five Text Size steps), `verticalPadding` 6 pt top and bottom, filter chrome 43 pt while filtering (scaled with text size), failure note 22 pt, scope band 32 pt.
- Height = rows × rowHeight + 12 + chrome (+ note, + band), capped as one total at `maximumHeight` = **400 pt** (`totalHeight`). Past the cap the list scrolls (`SwitcherView`, `ScrollViewReader` + `scrollTo` keeps the selection in view).
- "Rows" are drawn rows: every window row plus one heading per non-empty subgroup (`PanelMetrics.drawnRowCount` → `PanelLayout.make`). A query narrows them.
- Placement: `SwitcherPanel.center(in:)` centres the frame on the resolved display's `visibleFrame`. Nothing fits the height to the display; the 400 pt cap is what keeps it on screen today.
- Size is recomputed in `SwitcherPanelContent.update(windows:)` (re-centres) and `updateList(...)` (each keystroke; keeps the **top edge** and moves the bottom). `showNotice` grows the frame up to `maximumHeight`.
- Precedent for a size setting: `panelWidth` (Appearance → Panel → "Panel Width", `PanelWidth` steps, config key `panelWidth`, applied live through `AppDelegateSettings` `panel?.panelWidth = values.panelWidth`).

Visible rows today, derived from the numbers above: about 9.5 in filter mode and 10.8 on Cmd+Tab at the standard size, about 7.4 in filter mode at the largest Text Size. Measured below.

## How to get to it (user POV)

Cmd+P (filter) or Cmd+Tab with more windows than fit; the list scrolls. Planned setting: Settings → Appearance → Panel, next to "Panel Width" (expected place, confirm with the implementation).

## Driving it

`bash .claude/skills/verify-lanterna/drive-panel.sh <ROWS>` launches the debug build with `--sample-count <ROWS>` fixture rows, opens the filter panel by holding Command, prints the panel's frame (`position, size` in points), captures every display to `<evidence>/d1.png …`, presses Escape and stops its own PID. Fixture rows are deterministic, so the expected height is computable. Crop the panel from `d1.png` (Retina: pixels = points × 2 on the main display) to see how many rows show.

Baseline, measured on `main` 2026-10-23 (standard Text Size, filter mode):

| ROWS | frame size | expected | rows visible |
|---|---|---|---|
| 5 | 720 × 235 | 5×36 + 12 + 43 = 235 | all 5 |
| 40 | 720 × 400 | capped at 400 | 9 full + a cut 10th, then scroll |

Evidence: `.build/verify-evidence/20261023-152538-panel/` (5) and `.build/verify-evidence/20261023-152454-panel/` (40, `panel-40.png` is the crop).

## Checks (planned setting)

Let `N` be the configured row count, `h(s)` the row height at Text Size `s`, `c` the chrome for the mode (43 pt scaled in filter mode, 0 on Cmd+Tab).

1. **Settings surface.** The control appears in Appearance → Panel with a caption, a clear range, and a default. Capture with `drive-settings.sh Appearance`. The default must reproduce today's panel exactly (both rows of the baseline table) so users who never touch it see no change. If the setting counts rows while today's cap counts points, say which default was chosen and re-measure the 40-row case.
2. **Config.** The new key round-trips through `debug/config.json`, is absent at its default, and an out-of-range or non-integer value is reported like `panelWidth`'s issue (`main.swift` logs `panelWidthIssue`) instead of crashing or silently clamping without a note. Back up and restore the config.
3. **Height formula.** With `N` set to 5, 10 and 20, `drive-panel.sh 40` must report height `N × h(standard) + 12 + 43` and show exactly `N` full rows, no partial row at the bottom. Repeat one value at the smallest and largest Text Size.
4. **Fewer windows than N.** `drive-panel.sh 3` with `N = 20`: the panel shrinks to the content (`3 × 36 + 12 + 43 = 163`), no blank band below the rows.
5. **Headings count.** With fixture rows that include a parked subgroup (minimized/hidden), `N` counts heading rows as rows, as `drawnRowCount` does; the panel never shows `N` window rows plus extra headings beyond the cap.
6. **Screen fit.** With `N` large (e.g. 50) and `drive-panel.sh 60`, the panel stays inside the display's `visibleFrame` on every connected display (this machine has five, including a 1440 × 2560 portrait and a 2388 × 1668 one): top below the menu bar, bottom above the Dock. The cap becomes `min(N rows, visible height − margin)`. Today nothing clamps height to the display, so this is new code to prove.
7. **Narrowing keeps the top edge.** In filter mode type a query that cuts the list from above `N` to below it and back (`updateList`). The top edge stays put, the bottom moves, and growing back never pushes the bottom off the display.
8. **Failure note and scope band.** With the panel at its cap, a failure note (`showNotice`) and the scope band still fit; their growth must respect the new cap, not the old 400 pt constant.
9. **Both switchers and mirrored panels.** Cmd+Tab and the parallel switcher (Opt+Tab) follow the setting the way `panelWidth` does (decide: shared or per switcher, and check that the Switchers tab does not grow a conflicting control). Mirrored panels on other displays (`MirroredPanelSurface`) size the same.
10. **Live apply.** Changing the value while the app runs takes effect on the next panel showing, without a relaunch.
11. **Scrolling still follows the selection.** With more rows than `N`, moving the selection past the last visible row scrolls it into view (regression guard for `ScrollViewReader`).
12. **Cost.** `panel shown X ms` in the log for `N = 50` with 60 rows vs the default: no visible slowdown.

## Gotchas

- `keystroke "p" using command down` is turned away (`Command was already up by the time the press arrived`); hold Command with `key down command` as `drive-panel.sh` does.
- The log names the press `Cmd+Space` although the registered key is `Cmd+P`; not related to height, but don't grep for `Cmd+P`.
- System Events lists the panel as a window of the process, so `get {position, size} of every window` reads its frame; Settings must be closed or it shows up too.
- `swift package clean` deletes `.build/verify-evidence/`.
