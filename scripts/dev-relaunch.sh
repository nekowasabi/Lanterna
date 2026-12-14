#!/usr/bin/env bash
# Rebuilds this checkout into .build/Lanterna.app, drops its Accessibility and
# Input Monitoring grants, launches it, and relaunches once both are given.
# Why: the bundle is ad-hoc signed, so every build has a new cdhash and the
# old grants stop matching while System Settings still shows them on. Lanterna
# reads the grants only at launch, so grants given later need a relaunch.
# With both missing, the app's own onboarding window asks for the two.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
app="$repo/.build/Lanterna.app"
exe="$app/Contents/MacOS/Lanterna"
bundle_id="net.p3ac0ck.app.Lanterna"
logs="$HOME/Library/Application Support/Lanterna/Logs/development"

# Matches this checkout's bundle only, so /Applications/Lanterna.app survives.
quit_lanterna() {
  pkill -f "^$exe$" || true
  while pgrep -f "^$exe$" >/dev/null; do sleep 0.2; done
}

# Prints true/false once the new launch's log has the modifier monitor line,
# empty if it never does. The Accessibility warning is written before it.
# shellcheck disable=SC2012 # log names are timestamps; ls -t is the simplest newest-first
launch_and_read_grant() {
  local before newest
  before=$(ls -t "$logs" 2>/dev/null | head -n 1 || true)
  open "$app"
  for _ in $(seq 1 50); do
    newest=$(ls -t "$logs" 2>/dev/null | head -n 1 || true)
    if [[ -n "$newest" && "$newest" != "$before" ]] &&
      grep -q 'modifier monitor' "$logs/$newest"; then
      if grep -q -e 'accessibility permission not granted' -e 'modifier monitor could not start' "$logs/$newest"; then
        echo false
      else
        echo true
      fi
      return
    fi
    sleep 0.2
  done
}

echo "==> quitting the running dev build"
quit_lanterna

echo "==> rebuilding $app"
swift build --package-path "$repo" --triple arm64-apple-macosx26.0
version=$(git -C "$repo" describe --tags --abbrev=0 | sed 's/^v//')
bash "$repo/scripts/assemble-app.sh" "$repo/.build/debug/Lanterna" "$version" "$app"

echo "==> removing the Accessibility and Input Monitoring grants for $bundle_id"
tccutil reset Accessibility "$bundle_id"
tccutil reset ListenEvent "$bundle_id"

if pgrep -f '^/Applications/Lanterna.app/' >/dev/null; then
  echo "WARN: /Applications/Lanterna.app is running and also takes Cmd+Tab; quit it from its menu bar icon." >&2
fi

echo "==> launching"
granted=$(launch_and_read_grant)
while [[ "$granted" != true ]]; do
  if [[ -z "$granted" ]]; then
    echo "ERROR: no modifier monitor line in the newest log under $logs; is the app running? (pgrep -f '$exe')" >&2
    exit 1
  fi
  if [[ ! -t 0 ]]; then
    # Not "run make again": that would reset the grant just given.
    echo "Accessibility or Input Monitoring is not granted. Turn both on from the Lanterna window, then relaunch without rebuilding:" >&2
    echo "  pkill -f '^$exe$'; open '$app'" >&2
    exit 1
  fi
  echo "Turn on Accessibility and Input Monitoring from the Lanterna window, then press Enter to relaunch."
  read -r _
  quit_lanterna
  granted=$(launch_and_read_grant)
done

echo "OK: Lanterna is running with Accessibility and Input Monitoring granted (pid $(pgrep -f "^$exe$"))"
