#!/bin/sh
# Builds the app for the simulator, installs it, then runs the gesture tests and prints what the app logged.
# Usage: sh tests/ui/run.sh [test name, e.g. testPullPlainPage]   (no name: all tests)
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")/../.." || exit 1
OUT=/tmp/unhooked-ui
mkdir -p "$OUT" /tmp/unhooked-ui-pages
cp tests/ui/pages/*.html /tmp/unhooked-ui-pages/
rm -f "$OUT"/*.log "$OUT"/*.png
: > "$OUT/status.txt"
: > tests/ui/out/status.txt 2>/dev/null
xcodebuild -project Unhooked.xcodeproj -scheme Unhooked -configuration Debug -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath /tmp/unhooked-dd CODE_SIGNING_ALLOWED=NO build > /tmp/unhooked-build.log 2>&1
grep -E "error:|BUILD" /tmp/unhooked-build.log | head -20 >> "$OUT/status.txt"
grep -q "BUILD SUCCEEDED" /tmp/unhooked-build.log || { mkdir -p tests/ui/out; cp "$OUT/status.txt" tests/ui/out/status.txt; echo DONE >> tests/ui/out/status.txt; exit 1; }
xcrun simctl boot 'iPhone 17' >/dev/null 2>&1
UNHOOKED_APP=/tmp/unhooked-dd/Build/Products/Debug-iphonesimulator/Unhooked.app
TEST_RUNNER_UNHOOKED_APP_ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$UNHOOKED_APP/Info.plist") || exit 1
export TEST_RUNNER_UNHOOKED_APP_ID
xcrun simctl install 'iPhone 17' "$UNHOOKED_APP"
ONLY=""
[ -n "$1" ] && ONLY="-only-testing:GestureTests/GestureTests/$1"
xcodebuild test -project tests/ui/GestureTests.xcodeproj -scheme GestureTests -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath /tmp/unhooked-ui-dd $ONLY > /tmp/unhooked-uitest.log 2>&1
echo "tests exit $?" >> "$OUT/status.txt"
grep -E "error:|Test Case.*(passed|failed)|TEST (SUCCEEDED|FAILED)|Executed" /tmp/unhooked-uitest.log | head -30 >> "$OUT/status.txt"
# The full logs stay in the folder. The summary keeps the lines about touches, pulls and reloads,
# and for scrolling only the first and last position.
for f in "$OUT"/*.log; do
  echo "== $(basename "$f")" >> "$OUT/status.txt"
  grep -vE "page: list|scroll rest" "$f" >> "$OUT/status.txt"
  grep -E "page: list" "$f" | sed -n '1p;$p' >> "$OUT/status.txt"
  echo "   scroll rests: $(grep -c 'scroll rest' "$f"), list moves: $(grep -c 'page: list' "$f")" >> "$OUT/status.txt"
done
tail -40 /tmp/unhooked-uitest.log > "$OUT/xcodebuild-tail.txt"
# Copy the results into the project folder, where they are easier to find.
mkdir -p tests/ui/out
cp "$OUT"/* tests/ui/out/ 2>/dev/null
echo DONE >> tests/ui/out/status.txt
