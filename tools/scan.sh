#!/bin/sh
# Exercise key-down, timed display ticks and release, without system key repeats.
set -eu
cd "$(dirname "$0")/.."
bin=${1:-out/Grain.app/Contents/MacOS/Grain}
: "${GRAIN_DEV:?set GRAIN_DEV to the development sample}"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/grain-scan.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
swift tools/scan_sample.swift "$GRAIN_DEV" "$scratch"
export GRAIN_DEV="$scratch"
export GRAIN_TRACE=1 GRAIN_MUTE=1 GRAIN_VERIFY=1 GRAIN_MEDIA=1
export GRAIN_SCRIPT='wait 65;click 885 420 section;hold 124 focused;wait 220;up 124 land;wait 84;check resume;hold 123 zip_left;wait 130;up 123 land;wait 75;check resume;key 53 close;wait 58;key 123 focused;wait 44;key 53 close;wait 46;button 11 globe;wait 62;click 145 318 place;key 124 start_set;wait 56;key 53 close;wait 60;key 53 city_back;wait 52;button 10 home;wait 48;type kyoto;key 124 start_set;wait 72'
perl -e 'alarm 35; exec @ARGV' "$bin" 2>out/scan.log || { grep -E '^FAILED|^SCAN|^MEDIA|exception' out/scan.log;exit 1; }
grep -E '^SCAN|^MEDIA' out/scan.log
export GRAIN_DEV="$PWD/out/media-fixture"
test -s "$GRAIN_DEV/list.tsv"
export GRAIN_SCRIPT='wait 54;type 2023;wait 60;hold 124 start_set;steps 15;up 124 land;check last;wait 84;check resume;key 53 close;wait 62;button 88 video_set;wait 60;hold 124 start_set;steps 10;up 124 land;check video_adjacent2;wait 139;key 53 close;wait 60'
perl -e 'alarm 35; exec @ARGV' "$bin" 2>out/scan-hd.log || { grep -E '^FAILED|^SCAN|^MEDIA|exception' out/scan-hd.log;exit 1; }
grep -E '^SCAN|^MEDIA' out/scan-hd.log
grep -q '^MEDIA land fit 1536 1152 ' out/scan-hd.log
grep -q '^MEDIA land video 3840 2160 ' out/scan-hd.log
grep -q '^MEDIA land moving 3840 2160 ' out/scan-hd.log
test "$(grep -c '^PLAYER started' out/scan-hd.log)" = 1


# Start at the second of two favorites. Cross both boundaries of the library,
# jump by thumbnail, reverse twice around the strip and check bulk scope.
pair="$scratch/pair"
mkdir "$pair"
for f in "$GRAIN_DEV"/*.jpg "$GRAIN_DEV"/*.mp4; do ln -s "$f" "$pair/"; done
awk 'BEGIN {FS=OFS="\t"} NR==1 {$1-=345600} NR==2 || NR==3 {$6=4} NR>=4 {$1+=345600} {print}' "$GRAIN_DEV/list.tsv" >"$pair/list.tsv"
export GRAIN_DEV="$pair"
export GRAIN_SCRIPT='wait 60;button 89 pair;wait 55;click 420 236 photo_next2;wait 45;hold 124 zip_right;steps 16;up 124 land;check outside;wait 100;button 100007 last;wait 40;key 124 photo_open;wait 38;key 123 last;wait 38;hold 123 zip_left;steps 16;up 123 land;check photo_after_video;wait 72;check resume;key 53 close;wait 58;check pair;cmd 0 picked_pair;key 123 end_set;wait 44;button 100007 last;key 124 photo_open;check picked_pair;key 53 cancel_selection;button 100007 last;wait 48;button 80 only_current;wait 55;key 53 cancel_selection;button 100002 date_pair;wait 40;hold 124 date_after;steps 15;up 124 land;check date_pair;wait 60'
perl -e 'alarm 35; exec @ARGV' "$bin" 2>out/scan-pair.log || { grep -E '^FAILED|^SCAN|^MEDIA|exception' out/scan-pair.log; exit 1; }
grep -E '^SCAN|^MEDIA' out/scan-pair.log
grep -q '^MEDIA land moving 3840 2160 ' out/scan-pair.log
grep -q '^MEDIA land fit 1536 1152 ' out/scan-pair.log
test "$(grep -c '^PLAYER started' out/scan-pair.log)" = 1
