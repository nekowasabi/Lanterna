# Lanterna feature map

One file per user-facing feature. Each says how a user reaches it, how to drive it with the `verify-lanterna` harness (System Events + `screencapture`), and what end state proves it.

| Feature | File | Driven by `drive-settings.sh` |
|---|---|---|
| Settings window and its tabs | [settings-window.md](settings-window.md) | yes |
| Appearance mode (Light / Dark / System) | [appearance-mode.md](appearance-mode.md) | partly (open the tab only) |
| Switcher panel | [switcher-panel.md](switcher-panel.md) | filter panel via `drive-panel.sh` |
| Panel height (planned visible-row setting) | [panel-height.md](panel-height.md) | yes, `drive-panel.sh <ROWS>` |
| Windows on other Spaces (setting is on branch `feat/list-windows-on-every-space`, PR #224, not on `main`) | [other-spaces.md](other-spaces.md) | partly (Switchers tab; enumeration counts via `drive-real-windows.sh`) |

Last proven: 2026-10-23 on `main` (`bb861ba`), `settings-window.md` and `other-spaces.md` → Switchers tab, evidence `.build/verify-evidence/20261023-140006/`; `panel-height.md` and `switcher-panel.md` → filter panel at 5 and 40 rows, evidence `.build/verify-evidence/20261023-152538-panel/` and `20261023-152454-panel/`.
