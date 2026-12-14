#!/usr/bin/env bash
# Launches the already-built debug Lanterna with N fixture rows, opens the
# filter panel (Cmd+P) by holding Command, records the panel's frame,
# captures every display, and stops only the instance it started.
#
# Usage: bash .claude/skills/verify-lanterna/drive-panel.sh [ROWS]
# ROWS defaults to 40. Build first (drive-settings.sh does). The debug
# binary needs Input Monitoring and Accessibility. The installed
# /Applications/Lanterna.app must not be running, or it takes Cmd+P.
# Prints the panel lines from the log, the frame, and the evidence directory.
set -euo pipefail

rows="${1:-40}"
root="$(cd "$(dirname "$0")/../../.." && pwd)"
binary="$root/.build/debug/Lanterna"
out="$root/.build/verify-evidence/$(date +%Y%m%d-%H%M%S)-panel"
mkdir -p "$out"

if pgrep -f "$binary" >/dev/null; then
    echo "drive-panel: a debug instance is already running; refusing" >&2
    exit 1
fi

"$binary" --sample-count "$rows" >"$out/app.log" 2>&1 &
pid=$!
# A Command key left down would make every later keystroke a shortcut.
trap 'osascript -e "tell application \"System Events\" to key up command" >/dev/null 2>&1 || true; kill "$pid" 2>/dev/null || true' EXIT

se() {
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to $1"
}

for _ in $(seq 1 40); do
    [[ "$(se 'exists menu bar item 1 of menu bar 1' 2>/dev/null || true)" == "true" ]] && break
    sleep 0.25
done
sleep 1

# A plain `keystroke "p" using command down` releases Command before the
# press arrives and the app turns it away, so Command is held explicitly.
osascript -e 'tell application "System Events"
  key down command
  delay 0.2
  key code 35
  delay 1.0
end tell'
se 'get {position, size} of every window' >"$out/panel-frame.txt" 2>&1 || true
screencapture -x "$out/d1.png" "$out/d2.png" "$out/d3.png" "$out/d4.png" "$out/d5.png"
osascript -e 'tell application "System Events"
  key code 53
  delay 0.2
  key up command
end tell'
sleep 0.5

grep -E "panel shown|cancelled|turned away" "$out/app.log" || true
echo "frame: $(cat "$out/panel-frame.txt")"
echo "$out"
