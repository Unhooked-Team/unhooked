#!/bin/sh
# Screenshots of the intro, Help, the login help bar and the time line, in the simulator.
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")/../.." || exit 1
OUT=tests/probes/out/help
mkdir -p $OUT; rm -f $OUT/*.png
P=$(pwd)/tests/ui/pages
ID=com.unhookedteam.unhooked.dev
xcrun simctl boot 'iPhone 17' >/dev/null 2>&1
xcrun simctl install 'iPhone 17' /tmp/unhooked-dd/Build/Products/Debug-iphonesimulator/Unhooked.app
shot() { name=$1; shift; xcrun simctl terminate booted $ID >/dev/null 2>&1; xcrun simctl launch booted $ID "$@" >/dev/null; sleep ${WAIT:-4}; xcrun simctl io booted screenshot $OUT/$name.png >/dev/null 2>&1; }
for n in 4 5; do shot intro$n -showIntro YES -introPage $n; done
shot support -skipIntro YES -testPage $P/feed.html -testPath / -openHelp YES -helpPage support
shot login -skipIntro YES -testPage $P/login.html -testPath /accounts/login/
shot help -skipIntro YES -testPage $P/login.html -testPath /accounts/login/ -openHelp YES
shot help-login -skipIntro YES -testPage $P/login.html -testPath /accounts/login/ -openHelp YES -helpPage login
shot help-why -skipIntro YES -testPage $P/login.html -testPath /accounts/login/ -openHelp YES -helpPage why
shot help-safety -skipIntro YES -testPage $P/login.html -testPath /accounts/login/ -openHelp YES -helpPage safety
WAIT=6 shot feed -skipIntro YES -testPage $P/feed.html -testPath / -debugUsage 167
WAIT=6 shot feed-flash -skipIntro YES -testPage $P/feed.html -testPath / -debugUsage 1300 -extra.usageFlash 20
shot limits -skipIntro YES -testPage $P/feed.html -testPath / -openSettings YES
xcrun simctl terminate booted $ID >/dev/null 2>&1
echo DONE > $OUT/done.txt
