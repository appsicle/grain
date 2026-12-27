#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$PWD/$1"
app="$stage/Grain.app"
name=Grain-0.9.dmg
xcrun stapler validate "$app"
codesign --verify --deep --strict --verbose=2 "$app"
spctl --assess --type execute --verbose=4 "$app"
swift dmg/Layout.swift "$stage"
test ! -e "$stage/$name"
.dmg-venv/bin/dmgbuild -s dmg/settings.py -D stage="$stage" Grain "$stage/$name"
stat -f '%z bytes' "$stage/$name"
test "$(stat -f%z "$stage/$name")" -lt 26190000
