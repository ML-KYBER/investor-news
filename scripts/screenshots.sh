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
look=(--batteryState charged --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName "")
xcrun simctl status_bar "$sim" override --time 9:41 "${look[@]}"

xcodebuild build-for-testing -project "Investor news.xcodeproj" -scheme Tours -configuration Debug -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$build" -quiet
xcrun simctl uninstall "$sim" "$bundle"
xcrun simctl install "$sim" "$build/Build/Products/Debug-iphonesimulator/Investor news.app"
python3 scripts/seed.py "$sim" "$bundle"

walk() {
  TEST_RUNNER_SHOTS_DIR="$shots" xcodebuild test-without-building -project "Investor news.xcodeproj" -scheme Tours -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$build" -quiet "$@" || echo "Some tours reported a problem, see above"
}

system=(${(M)@:#SystemTour*})
others=(${@:#SystemTour*})
if (( $# == 0 )); then
  walk -skip-testing:Tours/SystemTour
elif (( $#others )); then
  walk "-only-testing:Tours/"$^others
fi
if (( $# == 0 || $#system )); then
  xcrun simctl status_bar "$sim" clear
  xcrun simctl status_bar "$sim" override "${look[@]}"
  walk -only-testing:Tours/SystemTour
fi

xcrun simctl status_bar "$sim" clear
python3 scripts/pictures.py "$shots" docs/images
