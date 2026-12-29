#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

tests=yes
build=no
for option in "$@"; do
    case "$option" in
        --quick) tests=no ;;
        --build) build=yes ;;
        *) echo "usage: scripts/check.sh [--quick] [--build]" >&2; exit 2 ;;
    esac
done

echo "Files, links and pictures"
python3 scripts/hygiene.py

if [ "$tests" = yes ]; then
    echo "Tests"
    scripts/test.sh
fi

if [ "$build" = yes ]; then
    xcode=/Applications/Xcode.app/Contents/Developer
    if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "$xcode" ] && xcode-select -p | grep -q CommandLineTools; then
        export DEVELOPER_DIR="$xcode"
    fi
    echo "The app"
    xcodebuild -project "Investor news.xcodeproj" -scheme "Investor news" -configuration Debug \
        -destination "generic/platform=iOS Simulator" -derivedDataPath "${BUILD_DIR:-/tmp/investor-news-build}" \
        -quiet build
fi

echo "All good"
