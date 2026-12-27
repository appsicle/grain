#!/bin/sh
# Larger than the preload window. All photos are generated locally.
set -eu
cd "$(dirname "$0")/.."
bin=${1:-out/Grain.app/Contents/MacOS/Grain}
name=${2:-photos}
export GRAIN_DEV="$PWD/out/photo-fixture" GRAIN_MEDIA=1 GRAIN_TRACE=1 GRAIN_MUTE=1 GRAIN_VERIFY=1
metric=MEDIA
if [ -n "${GRAIN_SHOT:-}" ]; then metric=OFFSCREEN; fi
if [ ! -d "$GRAIN_DEV" ]; then
  mkdir -p out
  stage=$(mktemp -d out/photo.XXXXXX)
  trap 'rm -rf "$stage"' EXIT
  for i in $(seq 0 23); do
    w=4032 h=3024
    if [ "$i" = 1 ]; then w=6048 h=4032; fi
    ffmpeg -v error -f lavfi -i "testsrc2=size=${w}x${h}:rate=1,noise=alls=8:all_seed=$i,hue=h=$((i*15))" \
      -frames:v 1 -q:v 3 "$stage/$i.jpg"
    printf '%s\t0\t0\t%s\t%s\t0\t0\t0\t%s.jpg\t0\n' "$((1700000000+i*50))" "$w" "$h" "$i" >> "$stage/list.tsv"
  done
  mv "$stage" "$GRAIN_DEV"
fi
export GRAIN_SCRIPT='wait 58;key 124 launch_first;wait 95;key 124 large_next;wait 114;double 640 375 detail;wait 128;double 640 375 reset;wait 32;key 53 close;wait 60;type 2023;wait 82;click 860 235 grid_jump;wait 95;button 100013 distant;wait 95;button 100005 revisit;wait 80;hold 124 zip_right;steps 5;up 124 land;wait 108;check resume'
for i in $(seq 1 "${RUNS:-3}"); do
  log="out/$name-$i.log"
  perl -e 'alarm 45; exec @ARGV' "$bin" 2>"$log" || { grep -E '^FAILED|^SCAN|^MEDIA|^OFFSCREEN|exception' "$log"; exit 1; }
  grep -E '^SCAN|^MEDIA|^OFFSCREEN' "$log"
  test "$(grep -c "^$metric detail photo 6048 4032 " "$log")" = 1
  for label in launch_first large_next grid_jump distant revisit land; do
    size='1536 1152'
    if [ "$label" = large_next ]; then size='1792 1195'; fi
    test "$(grep -c "^$metric $label fit $size " "$log")" = 1
  done
done
# Open a tile immediately after search, before the next rows have had time to load.
export GRAIN_SCRIPT='wait 58;type 2023;click 860 400 distant;wait 92;check resume'
for i in $(seq 1 "${RUNS:-3}"); do
  log="out/$name-immediate-$i.log"
  perl -e 'alarm 25; exec @ARGV' "$bin" 2>"$log" || { tail -15 "$log"; exit 1; }
  grep -q '^CACHE photo miss' "$log"
  grep "^$metric distant fit 1536 1152 " "$log"
done
