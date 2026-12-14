#!/usr/bin/env bash
# Launches the already-built debug Lanterna on real windows (no
# --sample-count), waits for the first enumeration summary, prints it,
# and stops only the instance it started.
#
# Usage: bash .claude/skills/verify-lanterna/drive-real-windows.sh
# Build first (drive-settings.sh does). The debug binary needs Accessibility;
# without it every application shows up under "skipped".
# Prints the summary lines and the evidence directory; it survives teardown.
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
binary="$root/.build/debug/Lanterna"
out="$root/.build/verify-evidence/$(date +%Y%m%d-%H%M%S)-real"
mkdir -p "$out"

if pgrep -f "$binary" >/dev/null; then
    echo "drive-real-windows: a debug instance is already running; refusing" >&2
    exit 1
fi

"$binary" >"$out/app.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT

# The first pass runs at launch; the wait after it lets a second pass land.
for _ in $(seq 1 60); do
    if grep -q "listed [0-9]* windows" "$out/app.log"; then
        sleep 3
        break
    fi
    sleep 0.5
done
grep -E "listed [0-9]+ windows" "$out/app.log" || echo "drive-real-windows: no summary line (see $out/app.log)" >&2
echo "$out"
