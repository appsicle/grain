#!/bin/sh
# Run the real viewer with two scratch videos. No Photos access or cloud writes.
set -eu
cd "$(dirname "$0")/.."
: "${GRAIN_VIDEO:?point GRAIN_VIDEO at a four-second test MP4}"
sample=$(mktemp -d "${TMPDIR:-/tmp}/grain-controls.XXXXXX")
trap 'rm -rf "$sample"' EXIT
cp "$GRAIN_VIDEO" "$sample/test.mp4"
for time in 1700000000 1700000050; do
    printf '%s\t37.78\t-122.42\t640\t360\t416\t0\t0\ttest.mp4\t4\n' "$time" >>"$sample/list.tsv"
done
export GRAIN_DEV="$sample" GRAIN_SHOT=1 GRAIN_TRACE=1 GRAIN_VERIFY=1 GRAIN_MUTE=1
for mode in classic magnet; do
    unset GRAIN_MAGNET
    start='wait 70'
    if test "$mode" = magnet; then
        export GRAIN_MAGNET=1
        start="$start;button 95 board_library;wait 40"
    fi
    for size in 860x600 1280x840 1728x1024; do
        echo "$mode $size"
        export GRAIN_SIZE="$size"
        export GRAIN_SCRIPT="$start;button 88 videos;wait 55;click 155 234 open;wait 65;button 90 stopped;wait 5;button 21 close;wait 50;button 80 select_mode;wait 5;cmd 0 group;wait 5;button 80 cancel_selection;wait 8;button 22 back;wait 18"
        "${1:-out/Grain.app/Contents/MacOS/Grain}"
    done
done
