#!/bin/sh
# Debug helper: run one probe file in the simulator as a computer browser. Usage: sh tests/probes/desk.sh <name> <address> <probe.js> [delay]
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")/../.." || exit 1
A='Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15'
cp tests/probes/$3 /tmp/unhooked-probe.js
O=/tmp/unhooked-out-d-$1.json; : > $O
xcrun simctl terminate 'iPhone 17' com.unhookedteam.unhooked.dev >/dev/null 2>&1
xcrun simctl launch 'iPhone 17' com.unhookedteam.unhooked.dev -skipIntro YES -userAgent "$A" -startURL "$2" -probeScript /tmp/unhooked-probe.js -probeOut $O -probeDelay ${4:-5} >/dev/null 2>&1
i=0; while [ ! -s $O ] && [ $i -lt 70 ]; do sleep 1; i=$((i+1)); done
cp $O tests/probes/out/d-$1.json
echo DONE > tests/probes/out/d-$1.done
