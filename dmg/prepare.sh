#!/bin/bash
# Prepare the Mac build from a clean release app with all production resources.
set -euo pipefail
cd "$(dirname "$0")/.."
test -d out/Grain.app
test -e Grain.entitlements
stage="$PWD/dmg18"
mkdir "$stage"
ditto out/Grain.app "$stage/Grain.app"
plutil -replace CFBundleVersion -string 18 "$stage/Grain.app/Contents/Info.plist"
swift dmg/IconCanvas.swift dmg/BlueChrome.png "$stage/icon.png"
./dmg/icon.sh "$stage" "$stage/icon.png"
sips -z 128 128 "$stage/icon.png" --out "$stage/favicon.png" >/dev/null
