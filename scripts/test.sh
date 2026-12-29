#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

xcode=/Applications/Xcode.app/Contents/Developer
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "$xcode" ] && xcode-select -p | grep -q CommandLineTools; then
    export DEVELOPER_DIR="$xcode"
fi

exec swift test --scratch-path "${TMPDIR:-/tmp}/investor-news-tests" "$@"
