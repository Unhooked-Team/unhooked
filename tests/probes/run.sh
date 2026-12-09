#!/bin/sh
# Debug helper: open one Instagram page in the simulator build and save the probe's report.
# Usage: sh tests/probes/run.sh <name> <address> [probe file] [delay seconds]
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
DIR="$(cd "$(dirname "$0")" && pwd)"
NAME="$1"; URL="$2"; PROBE="${3:-structure.js}"; DELAY="${4:-6}"
mkdir -p "$DIR/out"
cp "$DIR/$PROBE" /tmp/unhooked-probe.js
OUT="/tmp/unhooked-out-$NAME.json"
# Which app: the Debug id by default. UNHOOKED_APP_ID picks another, e.g. an older install that is still logged in.
ID="${UNHOOKED_APP_ID:-com.unhookedteam.unhooked.dev}"
: > "$OUT"
xcrun simctl terminate 'iPhone 17' "$ID" >/dev/null 2>&1
# EXTRA can carry more launch arguments, for example: EXTRA="-block.ads YES"
xcrun simctl launch --console-pty 'iPhone 17' "$ID" -skipIntro YES $EXTRA -startURL "$URL" -probeScript /tmp/unhooked-probe.js -probeOut "$OUT" -probeDelay "$DELAY" > "/tmp/unhooked-run-$NAME.log" 2>&1 &
i=0
while [ ! -s "$OUT" ] && [ $i -lt 70 ]; do sleep 1; i=$((i+1)); done
cp "$OUT" "$DIR/out/$NAME.json"
sleep "${SHOTWAIT:-0}"
xcrun simctl io 'iPhone 17' screenshot "$DIR/out/$NAME.png" >/dev/null 2>&1
echo "done $NAME"
