#!/bin/sh
# Measure fit and zoom separately. Direct jumps start in a fresh app process.
set -eu
cd "$(dirname "$0")/.."
test -s out/media-fixture/list.tsv || { echo "Run ./tools/media_fixture.sh first"; exit 1; }
bin=${1:-out/Grain.app/Contents/MacOS/Grain}
name=${2:-media}
export GRAIN_DEV="$PWD/out/media-fixture" GRAIN_MEDIA=1 GRAIN_TRACE=1 GRAIN_MUTE=1 GRAIN_VERIFY=1
warm='wait 60;type 2023;wait 60;click 150 240 photo_open;wait 95;double 640 400 detail;wait 110;double 640 400 reset;wait 40;key 124 photo_next;wait 95;key 124 photo_next2;wait 95;key 123 photo_reverse;wait 95;key 124 photo_return;wait 85;key 124 video_open;wait 140;key 124 video_adjacent;wait 120;key 124 video_adjacent2;wait 120;key 124 photo_after_video;wait 85;key 123 video_reverse;wait 120;key 53 close;wait 50'
direct='wait 60;type 2023;wait 65;click 420 236 direct_photo;wait 105;key 53 close;wait 62;click 872 235 direct_video;wait 145;key 53 close;wait 50'
set --
for i in $(seq 1 "${RUNS:-3}"); do
  log="out/$name-$i.log"
  export GRAIN_SCRIPT="$warm"
  perl -e "alarm 45; exec @ARGV" "$bin" 2>"$log" || { tail -12 "$log"; exit 1; }
  export GRAIN_SCRIPT="$direct"
  directlog="out/$name-direct-$i.log"
  perl -e "alarm 30; exec @ARGV" "$bin" 2>"$directlog" || { tail -12 "$directlog"; exit 1; }
  set -- "$@" "$log" "$directlog"
  echo "Completed media pass $i"
done
python3 tools/media.py "$@" >"out/$name.csv"
cat "out/$name.csv"
