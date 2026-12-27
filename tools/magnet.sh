#!/bin/sh
# Use a 1280 x 860 sample window. With no sample supplied, only use local app art.
set -eu
cd "$(dirname "$0")/.."
if [ -z "${GRAIN_DEV:-}" ]; then
  sample=$(mktemp -d "${TMPDIR:-/tmp}/grain-board.XXXXXX")
  trap 'rm -rf "$sample"' EXIT
  export GRAIN_DEV="$sample" GRAIN_SHOT=1
  for j in 0 1 2 3 4 5 6 7 8 9 10 11; do
    ln -s "$PWD/icon.png" "$sample/$j.png"
    printf '%s\t1.29\t103.85\t1024\t1024\t8\t0\t%s\t%s.png\n' "$((1700000000+j*86400))" "$j" "$j" >>"$sample/list.tsv"
  done
fi
test -s "$GRAIN_DEV/list.tsv"
export GRAIN_MAGNET=1 GRAIN_VERIFY=1 GRAIN_MUTE=1 GRAIN_TRACE=1
export GRAIN_SCRIPT='wait 60;move 640 410 board_home;rightclick 640 410 board_flip;wait 34;click 640 410 board_face;wait 32;drag 640 410 830 420 board_drag;wait 35;click 830 420 board_open;wait 35;key 124 board_next;wait 32;key 53 board_back;wait 55;button 97 board_second;wait 35;button 96 board_restore;wait 30;button 98 board_reset;wait 35;click 1015 590 board_ticket;wait 36;key 53 board_back;wait 55;button 95 board_library;wait 34;button 94 board_home;wait 40;cmdclick 640 410 board_select;wait 4;button 99 board_pin;wait 35;button 101 board_classic;wait 38;click 1040 799 board_pin;wait 38'
GRAIN_SCRIPT="$GRAIN_SCRIPT;button 101 board_classic;wait 38;type 2023;wait 42;check classic_grid;button 94 board_pin;wait 38"
GRAIN_SCRIPT="$GRAIN_SCRIPT;button 101 board_classic;wait 30;type 2023;wait 36;cmd 0 group;wait 5;button 94 board_pin;wait 35"
GRAIN_SCRIPT="$GRAIN_SCRIPT;button 101 board_classic;wait 38;key 124 classic_photo;wait 25;cmd 18 board_pin;wait 38;cmd 18 board_pin;wait 20"
GRAIN_SCRIPT="$GRAIN_SCRIPT;button 101 board_classic;wait 38;button 11 globe;wait 25;button 94 board_pin;wait 38;button 101 board_classic;wait 38;button 12 classic_clean;wait 25;button 94 board_pin;wait 38"
"${1:-out/Grain.app/Contents/MacOS/Grain}"
