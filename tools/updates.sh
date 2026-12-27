#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(plutil -extract CFBundleVersion raw Info.plist)
stage=".release/$build"
sample=$(mktemp -d "$stage/probe.XXXXXX")
trap 'rm -rf "$sample"' EXIT
app="$sample/Grain.app"
contents="$app/Contents"
plist="$contents/Info.plist"
bin="$contents/MacOS/Grain"
mkdir -p "$contents/MacOS" "$contents/Resources"
ditto "$stage/Grain.app/Contents/Frameworks" "$contents/Frameworks"
clang -fobjc-arc -F.sparkle -framework AppKit tools/update_probe.m -o "$bin"
unset GRAIN_DEV GRAIN_SHOT GRAIN_SCRIPT GRAIN_BENCH EXPECTED_BUILD TEST_TOGGLE
cp Info.plist "$plist"
plutil -replace CFBundleIdentifier -string "com.albertzhang.grain.probe.$$" "$plist"
codesign --force --sign - "$app"
TEST_TOGGLE=1 "$bin"
if [[ "${1:-}" = "--menu" ]]; then exit 0; fi
cp Info.plist "$plist"
if [[ $# -gt 0 ]]; then
    [[ "$1" = https://* ]]
    plutil -replace SUFeedURL -string "$1" "$plist"
fi
plutil -replace CFBundleVersion -string "$((build - 1))" "$plist"
codesign --force --sign - "$app"
EXPECTED_BUILD="$build" "$bin" -SUEnableAutomaticChecks NO
plutil -replace CFBundleVersion -string "$build" "$plist"
codesign --force --sign - "$app"
"$bin" -SUEnableAutomaticChecks NO
