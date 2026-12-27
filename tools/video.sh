#!/bin/sh
# Supply a scratch folder with a four-second test.mp4. Never open Apple Photos.
set -eu
cd "$(dirname "$0")/.."
: "${GRAIN_VIDEO:?point GRAIN_VIDEO at a test MP4}"
test -s "$GRAIN_VIDEO"
fixture=$(mktemp -d "${TMPDIR:-/tmp}/grain-video.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
mkdir -p out "$fixture/saved"
cp "$GRAIN_VIDEO" "$fixture/test.mp4"
printf '1700000000\t0\t0\t640\t360\t32\t0\t0\ttest.mp4\t4\n1700000050\t0\t0\t640\t360\t32\t0\t0\ttest.mp4\t4\n' > "$fixture/list.tsv"
export GRAIN_DEV="$fixture" GRAIN_VERIFY=1 GRAIN_MUTE=1 GRAIN_TRACE=1 GRAIN_TEST_EXPORT="$fixture/saved"
export GRAIN_SCRIPT="wait 70;button 88 videos;wait 65;click 155 241 open;wait 165;key 124 video_next;wait 165;button 90 stopped;wait 8;key 53 close;wait 55;cmd 0 group;button 82 bulk_download;wait 80"
"${1:-out/Grain.app/Contents/MacOS/Grain}" 2>out/vidperf.log
awk -F'[= ]' '/PLAYER position=/ && $3+0 > 0.05 && $5==1 { played++ } END {exit played!=2}' out/vidperf.log
grep -q '^EXPORTED 2 2$' out/vidperf.log
set -- "$fixture/saved"/*/*.mp4
test "$#" = 2
for movie in "$@"; do cmp "$fixture/test.mp4" "$movie"; done
echo "Playback advanced and both originals match."
