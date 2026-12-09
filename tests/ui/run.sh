#!/bin/sh
# Builds the app for the simulator, installs it, then runs the gesture tests and prints what the app logged.
# Usage: sh tests/ui/run.sh [test names, e.g. testCallIn testCallOut]   (no name: all tests)
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
# Which simulator: UNHOOKED_SIM="iPhone 13 mini" sh tests/ui/run.sh ...  (default "iPhone 17")
SIM="${UNHOOKED_SIM:-iPhone 17}"
cd "$(dirname "$0")/../.." || exit 1
mkdir -p tests/ui/out
RUN=$(mktemp -d "$PWD/tests/ui/out/run.XXXXXX") || exit 1
echo "$RUN"
OUT="$RUN/results"
mkdir -p "$OUT"
export TEST_RUNNER_UNHOOKED_UI_OUT="$OUT"
export TEST_RUNNER_UNHOOKED_PAGES="$PWD/tests/ui/pages"
DD="$PWD/DerivedData"
xcodebuild -project Unhooked.xcodeproj -scheme Unhooked -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,name=$SIM" -derivedDataPath "$DD/app" CODE_SIGNING_ALLOWED=NO build > "$RUN/build.log" 2>&1
grep -E "error:|BUILD" "$RUN/build.log" | head -20 >> "$OUT/status.txt"
grep -q "BUILD SUCCEEDED" "$RUN/build.log" || { mkdir -p tests/ui/out; cp "$OUT/status.txt" tests/ui/out/status.txt; echo DONE >> tests/ui/out/status.txt; exit 1; }
xcrun simctl boot "$SIM" >/dev/null 2>&1
UNHOOKED_APP="$DD/app"/Build/Products/Debug-iphonesimulator/Unhooked.app
TEST_RUNNER_UNHOOKED_APP_ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$UNHOOKED_APP/Info.plist") || exit 1
export TEST_RUNNER_UNHOOKED_APP_ID
xcrun simctl install "$SIM" "$UNHOOKED_APP"
ONLY=""
for test in "$@"; do
  [ -n "$test" ] && ONLY="$ONLY -only-testing:GestureTests/GestureTests/$test"
done
xcodebuild test -project tests/ui/GestureTests.xcodeproj -scheme GestureTests -destination "platform=iOS Simulator,name=$SIM" -derivedDataPath "$DD/ui" $ONLY > "$RUN/test.log" 2>&1
result=$?
echo "tests exit $result" >> "$OUT/status.txt"
grep -E "error:|Test Case.*(passed|failed)|TEST (SUCCEEDED|FAILED)|Executed" "$RUN/test.log" | head -30 >> "$OUT/status.txt"
# The full logs stay in the folder. The summary keeps the lines about touches, pulls and reloads,
# and for scrolling only the first and last position.
for f in "$OUT"/*.log; do
  [ -f "$f" ] || continue
  echo "== $(basename "$f")" >> "$OUT/status.txt"
  grep -vE "page: list|scroll rest" "$f" >> "$OUT/status.txt"
  grep -E "page: list" "$f" | sed -n '1p;$p' >> "$OUT/status.txt"
  echo "   scroll rests: $(grep -c 'scroll rest' "$f"), list moves: $(grep -c 'page: list' "$f")" >> "$OUT/status.txt"
done
tail -40 "$RUN/test.log" > "$OUT/xcodebuild-tail.txt"
# Copy the results into the project folder, where they are easier to find.
mkdir -p tests/ui/out
cp "$OUT"/* tests/ui/out/ 2>/dev/null
echo DONE >> tests/ui/out/status.txt
exit "$result"
