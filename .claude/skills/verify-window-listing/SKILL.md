---
name: verify-window-listing
description: Check that every window a user can see, owned by another app, becomes a row in Lanterna's switcher list, over the whole input domain and on the real app. Use when changing which applications or windows are enumerated (RunningApplicationInfo, WindowKind, AXApplicationWindowReader, WindowEnumerator), or when a user reports a window (an update dialog, a menu-bar app's window) missing from Cmd+Tab or the filter.
---

# verify-window-listing

## The promise

**Property:** a window the user can see (role `AXWindow` or unreadable, subrole standard or dialog, a non-zero window-server id) owned by another process becomes exactly a row of the switcher list when the process is `.regular`, or when it is `.accessory` and the window server lists that window on screen, below the menu bar's level (`CGWindowLevelForKey(.mainMenuWindow)`), and not transparent.

**Harm when broken:** the user cannot reach a window that is on screen. The report that started this: Sparkle update dialogs of menu-bar apps (Rectangle Pro is `LSUIElement`, so `.accessory`) never appear in Cmd+Tab or the filter.

Three guard properties keep a fix honest:

- **B** a non-window (`AXScrollArea`, the Finder desktop), a floating panel, or a window with no id never becomes a window row.
- **C** only a `.regular` app may get a row standing for the app itself (a windowless row). Without this, a fix that admits `.accessory` apps floods the list with every menu-bar agent.
- **D** Lanterna's own process never gets a row.
- **E** a menu-bar app's window the window server does not list as ordinary never becomes a row. Barbee keeps 15 alpha-0 windows at layers 25 and 26 and Superwhisper a layer-27 overlay, all reported by accessibility as `AXDialog` / `AXSystemDialog` with ids; without E they flooded the list (23 to 39 rows) and reading every agent slowed a pass from about 0.3 s to about 1.2 s.

## Status at the sync commit

All five properties hold. The original finding is fixed. `RunningApplicationInfo.admission` admits a Dock app as `.everyWindow` and a menu-bar app as `.only(ids)` when `ordinaryWindowsByOwner` (one `CGWindowListCopyWindowInfo` call per pass) lists an ordinary window for it; `WindowEnumerator.assemble` gives a windowless row only to `.everyWindow` and keeps only the admitted ids for `.only`. The Groups tab keeps its old list by filtering on `.everyWindow`.

Before the fix, A failed with 72 counterexamples, all `.accessory` apps: candidacy required `.regular`, so a menu-bar app's window never got a row and no log named it.

Unverified: the real Sparkle dialog's subrole and window level. Relaunching Rectangle Pro with `SULastCheckTime` reset ran a check but showed no dialog. If Sparkle reports it as `AXFloatingWindow`, `WindowKind.classify` still drops it.

Do not weaken a property or shrink the domain to make the check pass.

## Does my change touch this?

Yes if the diff touches any of these (the coverage record):

| Check | Code it covers |
|---|---|
| Candidacy | `Sources/Lanterna/Window/RunningApplicationInfo.swift`: `admission(activationPolicy:processIdentifier:currentProcess:ordinaryWindows:)` (called directly by the harness) and `ordinaryWindowsByOwner` (unit-tested in `WindowEnumeratorTests`; the harness supplies its result as `WindowServerReport`) |
| Classification | `Sources/Lanterna/Model/WindowKind.swift`: `classify(role:subrole:)` |
| Reading | `Sources/Lanterna/Window/ApplicationWindowReader.swift`: `AXApplicationWindowReader` (`outcome` static and instance, `attribute`, `send`, `windowID`, `windowElements`) |
| Assembly | `Sources/Lanterna/Window/WindowEnumerator.swift`: `enumerate`, `assemble` (the `WindowAdmission` switch), `row(standingFor:)`, `item(for:)` |
| Callers of candidacy | `WindowEnumerator.enumerateListableApplicationsOffMainThread` (the switcher list) and `Sources/Lanterna/UI/SettingsManualGroups.swift` (the Groups tab's app list, filtered back to `.everyWindow`; not checked by the harness) |

Not covered: windows on other Spaces or minimized windows of menu-bar apps (the window server is asked for on-screen windows only, so they are not listed); one window per app (the enumerator handles each record independently, so this is a representative bound, not a proof for many windows); an app whose read fails is skipped whole and not exercised here; attribute values are representative classes (one blank, one whitespace, one real title; one non-zero id), not every string; `Sources/Lanterna/Window/LiveDockBadgeReader.swift` keeps its own copy of the `.regular` rule for badges; the Space probe (`WindowProbe`, `includesOtherSpaces`); display modes, exclusion rules, and scope that hide rows later in `PanelLayout`/`PanelFilter` (the promise is about the list, not what a filter shows).

**Sync commit:** `d9217b5` plus the accessory fix in the working tree (not yet committed). Once the fix is committed, re-read the covered files at that commit and move this line to it. The harness was confirmed to describe the code above with the fix applied. To see whether the code moved since:

```bash
git log --oneline d9217b5..HEAD -- Sources/Lanterna/Window/RunningApplicationInfo.swift Sources/Lanterna/Model/WindowKind.swift Sources/Lanterna/Window/ApplicationWindowReader.swift Sources/Lanterna/Window/WindowEnumerator.swift
```

Move the sync commit forward only after you have re-read those files at the new commit and confirmed the harness still feeds them the way the code runs (same candidacy guard, same attributes read, same enumerator entry).

## Check items, in order

Run from the repo root. Do not start item 2 before item 1 has a result.

1. **Observe the symptom on the real app.** `bash .claude/skills/verify-window-listing/repro.sh`. It builds the debug app and `probe.swift` as `.build/verify-listing/lanterna-listing-probe` (a one-window app run as `.accessory` or `.regular`), then compares `drive-real-windows.sh` summaries: no probe, accessory probe, regular probe (control). Needs Accessibility for the debug binary (see `verify-lanterna`); a `skipped` warning means it is missing.
   - `LISTED` (exit 0): the accessory probe's window became a row. Expected at the sync commit.
   - `REPRODUCED` (exit 3): it got no row. The finding is back.
   - `INCONCLUSIVE` (exit 2): another app opened or closed a window mid-run; rerun.
   - Any other non-zero exit is the script failing (build error, a debug instance already running, no summary line); read its output, it is not a result.
2. **Silent path is visible.** In the same output, `repro.sh` reports whether the accessory run's `app.log` names the probe. With `LISTED` the count shows the probe and the log need not name it. If a policy is dropped on purpose and the count does not rise, the log must name the dropped app with a reason; a drop that leaves neither is the failure. Also compare the baseline with about 25 windows / 25 apps and a pass time under about 0.4 s on the author's machine; a jump means menu-bar furniture is getting in.
3. **Exhaustive check.** `bash .claude/skills/verify-window-listing/check.sh`, or the ordinary suite (`bash scripts/test.sh`), which now includes it. It runs `Tests/LanternaTests/ListingPromiseTests.swift`: 15558 cases (3 activation policies × own/other process × 3 roles × 8 subroles × 3 titles × minimized × fullscreen × 3 ids × 3 window-server reports, plus an app with no window per policy and process), each through the real `admission` → `AXApplicationWindowReader` (fed by `FakeApplication`) → `WindowEnumerator.enumerate`. Expected at the sync commit: no issues.

## Reading a failure

Each issue names the property, the count, and up to five cases like `accessory app, role AXWindow, subrole AXDialog, title "", minimized false, fullscreen false, id 42 -> no row`.

- **Real bug:** the case is one the code really meets (an app of that policy reporting those attributes) and the row is wrong. Report it with that sentence, translated into the steps above.
- **Modeling error:** the harness feeds the code differently from production. Check, in this order: every field `RunningApplicationInfo` gains is set from the listing case in `rows(for:)`, not left at a default; the candidacy guard in `ListingPromiseTests.rows(for:)` still matches `regularApplications()`; `FakeApplication.attributeResult` still answers every attribute `AXApplicationWindowReader.outcome(for:)` reads (a new attribute would fall through to the fake's defaults: standard window, title `Window 0`); `windowIDResult` still matches how `windowID(of:)` maps errors. Fix the harness, never the property.
- **The count changed with no product change:** the domain changed. The test expects `checked == 5190`; update that number only together with the domain lists and this file.

## Updating after an intended change

- A change to which menu-bar windows count as ordinary (level, alpha, on-screen): change `ordinaryWindowsByOwner` and its unit test, and rerun item 1 to compare the baseline count and pass time.
- A new subrole or role rule: add the value to `ListingCase.subroles` / `roles`, decide which property it falls under, update the count and this file.
- A new filter in `listableApplications()` or `admission` (bundle id, process kind, ...): mirror it in `rows(for:)` and add its inputs to the domain.
- `.prohibited` apps and undetermined subroles on menu-bar apps are left unspecified (no property asserts either way). If the product starts to decide them, add a property.

## Proof this check can fail

After the fix, each scratch break was caught and then reverted:

- `admission` returning `nil` for `.accessory` (the original bug): A failed with 72 counterexamples.
- `assemble` keeping every record of a `.only` app: E failed with 96 counterexamples.
- `admission` returning `.everyWindow` for `.accessory` (the naive fix): C failed with 1729 and E with 1345 counterexamples.

Before the fix (domain of 5190 cases):

- `WindowKind.classify` returning `nil` for dialogs: A rose from 72 to 120 counterexamples.
- `isCandidate` without `processIdentifier != currentProcess`: D failed with 673 counterexamples.
- `isCandidate` admitting `.accessory` (the naive fix): A dropped to 0, C failed with 577 counterexamples, and `repro.sh` printed `LISTED`.
- `WindowKind.classify` returning `.standard` for floating subroles: B failed with 48 counterexamples.
- `WindowEnumerator.assemble` filtering out `.dialog` records: A rose from 72 to 120.
