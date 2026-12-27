#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
identity=${GRAIN_SIGN_IDENTITY:?Set GRAIN_SIGN_IDENTITY to a Developer ID Application certificate}
stage="$PWD/$1"
case "$2" in
app)
  app="$stage/Grain.app"
  framework="$app/Contents/Frameworks/Sparkle.framework"
  for binary in "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app" "$framework"; do
    codesign --force --options runtime --timestamp --sign "$identity" "$binary"
  done
  codesign --force --options runtime --timestamp --entitlements Grain.entitlements --sign "$identity" "$app"
  codesign --verify --deep --verbose=2 --strict "$app"
  codesign -dv --verbose=4 "$app"
  ditto -c -k --norsrc --keepParent "$app" "$stage/Grain-app.zip"
  ;;
dmg)
  disk="$stage/Grain-0.9.dmg"
  codesign --timestamp --identifier com.albertzhang.grain.dmg --sign "$identity" "$disk"
  codesign --verify --verbose=2 --strict "$disk"
  codesign -dv --verbose=4 "$disk"
  ;;
*) exit 2;;
esac
echo Signed
