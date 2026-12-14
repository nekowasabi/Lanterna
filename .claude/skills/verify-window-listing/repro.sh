#!/usr/bin/env bash
# Real-target check: does a window owned by a menu-bar (accessory) app reach
# Lanterna's list? Builds the debug app and a probe app, then compares the
# enumeration summary with no probe, an accessory probe, and a regular probe
# (the control). Prints REPRODUCED (exit 3), LISTED (exit 0), or
# INCONCLUSIVE (exit 2). Any other non-zero exit is the script itself failing
# (build error, a debug instance already running, no summary line).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
cd "$root"
out="$root/.build/verify-listing"
mkdir -p "$out"
swiftc -o "$out/lanterna-listing-probe" "$here/probe.swift"
bash scripts/generate-version.sh --dev >/dev/null
swift build --triple arm64-apple-macosx26.0 >"$out/build.log" 2>&1

probe_pid=""
trap '[ -n "$probe_pid" ] && kill "$probe_pid" 2>/dev/null || true' EXIT

# Prints "<windows> <applications> <evidence dir>" for one enumeration.
summary() {
    local text line dir
    text="$(bash "$here/../verify-lanterna/drive-real-windows.sh")"
    line="$(grep -E '^listed [0-9]+ windows' <<<"$text" | tail -1)"
    dir="$(tail -1 <<<"$text")"
    if grep -q 'skipped' <<<"$line"; then
        echo "repro: some applications were skipped: $line" >&2
    fi
    sed -E 's/^listed ([0-9]+) windows from ([0-9]+) applications.*/\1 \2/' <<<"$line" | tr -d '\n'
    echo " $dir"
}

with_probe() {
    "$out/lanterna-listing-probe" "$1" &
    probe_pid=$!
    sleep 2.5
    summary
    kill "$probe_pid" 2>/dev/null || true
    wait "$probe_pid" 2>/dev/null || true
    probe_pid=""
}

read -r base_w base_a _ <<<"$(summary)"
read -r acc_w acc_a acc_dir <<<"$(with_probe accessory)"
read -r reg_w reg_a _ <<<"$(with_probe regular)"
echo "baseline:  $base_w windows / $base_a apps"
echo "accessory: $acc_w windows / $acc_a apps  (log: $acc_dir/app.log)"
echo "regular:   $reg_w windows / $reg_a apps"
# The silent path: an accessory app with a window either shows up in the
# count or is named in the log; today it is neither.
if grep -q 'lanterna-listing-probe' "$acc_dir/app.log"; then
    echo "log names the accessory probe:"
    grep 'lanterna-listing-probe' "$acc_dir/app.log"
else
    echo "log does not name the accessory probe"
fi

if [ "$reg_w" -ne $((base_w + 1)) ]; then
    echo "INCONCLUSIVE: the regular control did not add exactly one window (other windows changed); rerun"
    exit 2
elif [ "$acc_w" -eq "$base_w" ]; then
    echo "REPRODUCED: the accessory probe's standard window got no row"
    exit 3
elif [ "$acc_w" -eq $((base_w + 1)) ]; then
    echo "LISTED: the accessory probe's window became a row"
else
    echo "INCONCLUSIVE: accessory count moved by $((acc_w - base_w)); rerun"
    exit 2
fi
