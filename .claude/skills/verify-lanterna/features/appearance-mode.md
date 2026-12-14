# Appearance mode

Chooses whether Lanterna's windows (settings, guide, panel) follow the system or force Light or Dark. It is stored as `appearanceMode` in the config file and applied to the settings window as `NSAppearance` at open and on every change (`SettingsWindow.init`, `AppDelegate.openSettings` → `onChange`).

## Sub-features

- System / Light / Dark choice on the Appearance tab.
- Live re-apply: changing it while Settings is open updates `settingsWindow.appearance` immediately.

## How to get to it (user POV)

`◈` → "Settings…" → Appearance tab → the appearance picker.

## Driving it with System Events

1. Back up `~/Library/Application Support/Lanterna/debug/config.json`.
2. `drive-settings.sh Appearance` shows the tab. To change the mode, extend the drive with a click on the picker's pop-up button inside `window "Lanterna Settings"`. Find it with `entire contents of window "Lanterna Settings"` and select it by its label rather than its index.
3. Proof: capture before and after the change. The toolbar band and the text color flip together, and `appearanceMode` in the debug config changes to match.
4. Restore the config backup.

## Gotchas

- Not yet driven end to end. The picker's accessibility path is unconfirmed.
- This changes the user's real debug config slot; always restore it.
