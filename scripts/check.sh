#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

for script in scripts/*.sh; do
    bash -n "$script"
done

xcrun swift-format lint --strict --configuration .swift-format --recursive Package.swift Sources Tests
plutil -lint Resources/Info.plist
git diff --check HEAD

swift test
swift test --configuration release
./scripts/build-app.sh

app="dist/AirShift.app"
test -s "$app/Contents/Resources/Assets.car"
test -s "$app/Contents/Resources/AirShift.icns"
cmp Design/AirShift.icon/Assets/Paper.svg "$app/Contents/Resources/Paper.svg"
cmp Design/AirShift.icon/Assets/Ink.svg "$app/Contents/Resources/Ink.svg"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' "$app/Contents/Info.plist")" = AirShift
