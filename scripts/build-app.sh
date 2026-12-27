#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build --configuration release
bin="$(swift build --configuration release --show-bin-path)"
mkdir -p dist
stage="$(mktemp -d dist/.build.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
app="$stage/AirShift.app"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
install -m 755 "$bin/AirShift" "$app/Contents/MacOS/AirShift"
install -m 755 "$bin/AirShiftHelper" "$app/Contents/Helpers/AirShiftHelper"
codesign --force --sign - "$app/Contents/Helpers/AirShiftHelper"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -d dist/AirShift.app ]]; then
    mv dist/AirShift.app "$stage/previous.app"
fi
if ! mv "$app" dist/AirShift.app; then
    if [[ -d "$stage/previous.app" ]]; then
        mv "$stage/previous.app" dist/AirShift.app
    fi
    exit 1
fi
printf '%s\n' "$PWD/dist/AirShift.app"
