#!/bin/bash
# Publish the final, stapled disk. Changing even the ticket invalidates its signature.
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(plutil -extract CFBundleVersion raw Info.plist)
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
account=$(plutil -extract CFBundleIdentifier raw Info.plist)
stage=".release/$build"
disk=Grain-0.9.dmg
notes="dmg/notes/$version.html"
test -s "$notes"
test "$(.sparkle/bin/generate_keys --account "$account" -p)" = "$(plutil -extract SUPublicEDKey raw Info.plist)"
cmp Info.plist "$stage/Grain.app/Contents/Info.plist"
xcrun stapler validate "$stage/$disk"
codesign --verify --strict "$stage/$disk"
feed=$(mktemp -d "$stage/feed.XXXXXX")
trap 'rm -rf "$feed"' EXIT
cp "$stage/$disk" "$feed/"
cp "$notes" "$feed/${disk%.dmg}.html"
.sparkle/bin/generate_appcast --account "$account" --maximum-deltas 0 --embed-release-notes \
    --download-url-prefix "https://github.com/appsicle/grain/releases/download/v$version/" "$feed"
test -s "$feed/appcast.xml"
mv "$feed/appcast.xml" "$stage/appcast.xml"
(cd "$stage" && shasum -a 256 "$disk" >SHA256.txt)
