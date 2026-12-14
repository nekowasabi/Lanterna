#!/usr/bin/env bash
# Builds a debug Lanterna, opens Settings from the status menu on one tab,
# captures the window, and stops only the instance it started.
#
# Usage: bash .claude/skills/verify-lanterna/drive-settings.sh [TabTitle]
# TabTitle is a toolbar button title: General, Appearance, Switchers,
# Filter, Groups, Keyboard. Defaults to Switchers.
# Prints the evidence directory on success; it survives the teardown.
set -euo pipefail

tab="${1:-Switchers}"
root="$(cd "$(dirname "$0")/../../.." && pwd)"
binary="$root/.build/debug/Lanterna"
out="$root/.build/verify-evidence/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"

bash "$root/scripts/generate-version.sh" --dev >/dev/null
swift build --package-path "$root" --triple arm64-apple-macosx26.0 >"$out/build.log" 2>&1

# A second debug instance would put a second status item up and make the
# drive ambiguous; the installed stable app is left alone and does not matter.
if pgrep -f "$binary" >/dev/null; then
    echo "drive-settings: a debug instance is already running; refusing" >&2
    exit 1
fi

# --sample-count skips the onboarding guide (OnboardingNeed.isNeeded).
"$binary" --sample-count 3 >"$out/app.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT

se() {
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to $1"
}

# Ready means the status item is up, not merely that the process exists.
ready=false
for _ in $(seq 1 40); do
    if [[ "$(se 'exists menu bar item 1 of menu bar 1' 2>/dev/null || true)" == "true" ]]; then
        ready=true
        break
    fi
    sleep 0.25
done
if [[ "$ready" != true ]]; then
    echo "drive-settings: status item never appeared (see $out/app.log)" >&2
    exit 1
fi

# The real user path: status item "◈" -> "Settings…" -> toolbar tab.
se 'click menu bar item 1 of menu bar 1' >/dev/null
sleep 0.5
se 'click menu item "Settings…" of menu 1 of menu bar item 1 of menu bar 1' >/dev/null
sleep 1.5
se "click button \"$tab\" of toolbar 1 of window \"Lanterna Settings\"" >/dev/null
sleep 1

geometry="$(se 'get {position, size} of window "Lanterna Settings"')"
screencapture -x -R "${geometry// /}" "$out/$tab.png"
echo "$geometry" >"$out/geometry.txt"
echo "$out"
