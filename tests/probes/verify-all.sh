#!/bin/sh
# Rebuilds the app for the simulator and runs the verify probe on home, Explore and a profile.
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")/../.." || exit 1
xcodebuild -project Unhooked.xcodeproj -scheme Unhooked -configuration Debug -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath /tmp/unhooked-dd CODE_SIGNING_ALLOWED=NO build > /tmp/unhooked-build.log 2>&1
echo "BUILD EXIT:$?" > tests/probes/out/verify-status.txt
grep -E "error:" /tmp/unhooked-build.log >> tests/probes/out/verify-status.txt
xcrun simctl terminate 'iPhone 17' com.unhookedteam.unhooked.dev >/dev/null 2>&1
xcrun simctl install 'iPhone 17' /tmp/unhooked-dd/Build/Products/Debug-iphonesimulator/Unhooked.app
sh tests/probes/run.sh v-home https://www.instagram.com/ verify.js 7
sh tests/probes/run.sh v-explore https://www.instagram.com/explore/ verify.js 7
sh tests/probes/run.sh v-profile https://www.instagram.com/instagram/ verify.js 7
sh tests/probes/run.sh v-reelstab https://www.instagram.com/instagram/reels/ verify.js 7
echo "ALL DONE" >> tests/probes/out/verify-status.txt
