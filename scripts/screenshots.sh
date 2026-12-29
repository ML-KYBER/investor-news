#!/bin/zsh
set -e
cd "${0:A:h}/.."

sim=${SIM:-$(xcrun simctl list devices available | grep -m1 'iPhone 18 Pro (' | grep -oE '[0-9A-F-]{36}')}
build=${BUILD_DIR:-/tmp/investor-news-build}
shots=${SHOTS_DIR:-/tmp/investor-news-shots}
bundle=io.github.ml-kyber.investornews
mkdir -p "$shots"

xcrun simctl boot "$sim" 2>/dev/null || true
xcrun simctl bootstatus "$sim" > /dev/null
xcrun simctl status_bar "$sim" override --time "$(date -u -r "$(date -v9H -v41M +%s)" +%Y-%m-%dT%H:%M:00.000Z)" --batteryState charged --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName ""

xcodebuild build-for-testing -project "Investor news.xcodeproj" -scheme Tours -configuration Debug -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$build" -quiet
xcrun simctl uninstall "$sim" "$bundle"
xcrun simctl install "$sim" "$build/Build/Products/Debug-iphonesimulator/Investor news.app"
python3 scripts/seed.py "$sim" "$bundle"

only=()
for tour in "$@"; do
  only+=("-only-testing:Tours/$tour")
done
TEST_RUNNER_SHOTS_DIR="$shots" xcodebuild test-without-building -project "Investor news.xcodeproj" -scheme Tours -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$build" -quiet $only || echo "Some tours reported a problem, see above"

xcrun simctl status_bar "$sim" clear
python3 scripts/pictures.py "$shots" docs/images
