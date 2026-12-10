#!/bin/sh
# Raw App Store screenshots (intro pages, data safety) on the 6.9" simulator. Run tests/ui/run.sh on it first (it installs the app).
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")/../.." || exit 1
SIM="iPhone 18 Pro Max"
OUT=tests/probes/out/store
mkdir -p $OUT; rm -f $OUT/*.png
P=$(pwd)/tests/ui/pages
ID=com.unhookedteam.unhooked.dev
xcrun simctl boot "$SIM" >/dev/null 2>&1
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 >/dev/null 2>&1
shot() { name=$1; shift; xcrun simctl terminate "$SIM" $ID >/dev/null 2>&1; xcrun simctl launch "$SIM" $ID "$@" >/dev/null; sleep ${WAIT:-5}; xcrun simctl io "$SIM" screenshot $OUT/$name.png >/dev/null 2>&1; }
for n in 1 2 3 4 5; do shot intro$n -showIntro YES -introPage $n; done
shot safety -skipIntro YES -testPage $P/plain.html -testPath / -openHelp YES -helpPage safety
shot settings -skipIntro YES -testPage $P/plain.html -testPath / -openSettings YES
xcrun simctl terminate "$SIM" $ID >/dev/null 2>&1
echo DONE > $OUT/done.txt
