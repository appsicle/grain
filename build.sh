#!/bin/sh
# Builds a clean, signed bundle, preserving the previous build until signing succeeds.
set -eu
export PATH="$HOME/.blood/bin:$PATH"
cd "$(dirname "$0")"
mkdir -p out
stage=$(mktemp -d out/build.XXXXXX)
trap 'rm -rf "$stage"' EXIT
bundle=$stage/Grain.app
A=$bundle/Contents
blood build grain.main --release --opt 3 -o out/grain
mkdir -p "$A/MacOS" "$A/Resources"
cp out/grain "$A/MacOS/Grain"
cp Info.plist "$A/"
cp assets/* "$A/Resources/"
icons=$stage/g.iconset
mkdir -p "$icons"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" icon.png --out "$icons/icon_${s}x$s.png" >/dev/null
  d=$((s*2))
  sips -z "$d" "$d" icon.png --out "$icons/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$A/Resources/Grain.icns"
codesign --force --options runtime --entitlements Grain.entitlements --sign "${GRAIN_SIGN_IDENTITY:--}" "$bundle"
codesign --verify --strict "$bundle"
if [ -d out/Grain.app ]; then mv out/Grain.app "$stage/previous.app"; fi
mv "$bundle" out/Grain.app
echo built
