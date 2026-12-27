#!/bin/sh
# Run the Takeout controls against local app art. No Google session or Photos access.
set -eu
cd "$(dirname "$0")/.."
sample=$(mktemp -d "${TMPDIR:-/tmp}/grain-google.XXXXXX")
trap 'rm -rf "$sample"' EXIT
for j in 0 1 2 3 4 5 6 7 8 9 10 11; do
  case "$((j%3))" in
    0) art=7;;
    1) art=10;;
    2) art=15;;
  esac
  ln -s "$PWD/assets/intro-$art.jpg" "$sample/$j.jpg"
  printf '%s\t1.29\t103.85\t1024\t1024\t392\t0\t%s\t%s.jpg\n' "$((1700000000+j*86400))" "$j" "$j" >>"$sample/list.tsv"
done
unset GRAIN_MAGNET
export GRAIN_DEV="$sample" GRAIN_SHOT=1 GRAIN_MUTE=1 GRAIN_TRACE=1 GRAIN_VERIFY=1
export GRAIN_SCRIPT='wait 50;type google;wait 58;cmd 0 google_batch;wait 10;button 64 google_open;wait 6;button 85 bulk_delete;wait 8;check google_batch;key 53 cancel_selection;key 124 classic_photo;wait 36;button 63 google_open;wait 5;key 51 bulk_delete;wait 5;check classic_photo'
"${1:-out/Grain.app/Contents/MacOS/Grain}"
