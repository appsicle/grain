#!/bin/bash
# Make the full macOS icon family and a small mounted-volume icon.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$1
src=$2
mkdir -p "$dir"/{Grain,Volume}.iconset
for s in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=""
        if [ "$scale" = 2 ]; then suffix="@2x"; fi
        n=$((s*scale))
        file="icon_${s}x${s}${suffix}.png"
        sips -z "$n" "$n" "$src" --out "$dir/Grain.iconset/$file" >/dev/null
        if [ "$s" -le 128 ]; then cp "$dir/Grain.iconset/$file" "$dir/Volume.iconset/"; fi
    done
done
iconutil -c icns "$dir/Grain.iconset" -o "$dir/Grain.app/Contents/Resources/Grain.icns"
iconutil -c icns "$dir/Volume.iconset" -o "$dir/Volume.icns"
