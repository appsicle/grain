#!/bin/bash
# Prepare the Mac build from a clean release app with all production resources.
set -euo pipefail
cd "$(dirname "$0")/.."
test -d out/Grain.app
test -e Grain.entitlements
build=$(plutil -extract CFBundleVersion raw Info.plist)
[[ "$build" =~ ^[0-9]+$ ]]
stage="$PWD/.release/$build"
mkdir -p .release
cmp Info.plist out/Grain.app/Contents/Info.plist
./dmg/sparkle.sh
mkdir "$stage"
ditto out/Grain.app "$stage/Grain.app"
contents="$stage/Grain.app/Contents"
framework="$contents/Frameworks/Sparkle.framework"
mkdir -p "$contents/Frameworks"
ditto --arch arm64 .sparkle/Sparkle.framework "$framework"
# Grain isn't sandboxed. XPC services and headers are unnecessary in this build.
for dir in XPCServices Headers PrivateHeaders Modules; do
    rm -f "$framework/$dir"
    rm -rf "$framework/Versions/B/$dir"
done
cp .sparkle/LICENSE "$contents/Resources/Sparkle-LICENSE.txt"
swift dmg/IconCanvas.swift dmg/BlueChrome.png "$stage/icon.png"
./dmg/icon.sh "$stage" "$stage/icon.png"
sips -z 128 128 "$stage/icon.png" --out "$stage/favicon.png" >/dev/null
