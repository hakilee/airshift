#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

for script in scripts/*.sh; do
    bash -n "$script"
done

xcrun swift-format lint --strict --configuration .swift-format --recursive Package.swift Sources Tests
plutil -lint Resources/Info.plist Sources/AirShift/Resources/{en,ko}.lproj/Localizable.strings
python3 - <<'PY_LOCALIZATIONS'
import plistlib
import subprocess

catalogs = [
    plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", catalog]))
    for catalog in (
        "Sources/AirShift/Resources/en.lproj/Localizable.strings",
        "Sources/AirShift/Resources/ko.lproj/Localizable.strings",
    )
]
if catalogs[0].keys() != catalogs[1].keys() or not all(catalogs[1].values()):
    raise SystemExit("English and Korean must ship the same nonempty translation keys")
PY_LOCALIZATIONS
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

localizations="$app/Contents/Resources/AirShift_AirShift.bundle"
if [[ -d "$localizations/Contents/Resources" ]]; then
    localizations="$localizations/Contents/Resources"
fi
for language in en ko; do
    catalog="$localizations/$language.lproj/Localizable.strings"
    if [[ ! -s "$catalog" ]]; then
        printf 'Missing bundled localization: %s\n' "$catalog" >&2
        exit 1
    fi
done
