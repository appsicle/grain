#!/bin/sh
# Exercise the Clean up stage, including a non-adjacent pick and a reversal.
set -eu
cd "$(dirname "$0")/.."
bin=${1:-out/Grain.app/Contents/MacOS/Grain}
name=${2:-cleanup}
export GRAIN_DEV="$PWD/out/cleanup-fixture" GRAIN_MEDIA=1 GRAIN_TRACE=1 GRAIN_MUTE=1 GRAIN_VERIFY=1
if [ ! -d "$GRAIN_DEV" ]; then
  mkdir -p out
  stage=$(mktemp -d out/cleanup.XXXXXX)
  trap 'rm -rf "$stage"' EXIT
  for i in $(seq 0 15); do
    ffmpeg -v error -f lavfi -i "testsrc2=size=3024x4032:rate=1,noise=alls=8:all_seed=$i,drawbox=x=$((200+i*90)):y=1700:w=110:h=140:t=fill:color=red" \
      -frames:v 1 -q:v 3 "$stage/$i.jpg"
    printf '%s\t0\t0\t3024\t4032\t0\t0\t0\t%s.jpg\t0\n' "$((1700000000+i+(i/10)*40))" "$i" >> "$stage/list.tsv"
  done
  mv "$stage" "$GRAIN_DEV"
fi
export GRAIN_SCRIPT='wait 66;button 12 clean;wait 70;button 2000 anchor;wait 20;key 124 right1;wait 12;key 124 right2;wait 12;key 123 left1;wait 12;button 2008 jump8;wait 12;key 124 right9;wait 12;key 124 wrap0;wait 12;button 2005 jump5;wait 12;key 123 left4;wait 12;hold 124 burst;wait 52;up 124 settled;wait 30;key 36 best;wait 45'
for i in $(seq 1 "${RUNS:-3}"); do
  log="out/$name-$i.log"
  perl -e 'alarm 30; exec @ARGV' "$bin" 2>"$log" || { tail -20 "$log"; exit 1; }
  grep -E '^(FAILED|SCAN|MEDIA|OFFSCREEN|CACHE)' "$log"
  # Each switch must present the selected photo at fit resolution on its
  # first displayed frame. A fast key handler with a blurry frame fails.
  awk '
    /^ACTION / { frame[$3]=$2 }
    /^PRESENT / { presented[$2]=$3 }
    /^(MEDIA|OFFSCREEN) / && $3=="fit" && $4==960 && $5==1280 { ready[$2]=$6 }
    /^CACHE scrub / { if ($3!="hit") bad++; scans++ }
    END {
      n=split("right1 right2 left1 jump8 right9 wrap0 jump5 left4 burst settled best", labels, " ")
      for (i=1; i<=n; i++) {
        k=labels[i]
        t=presented[frame[k]]
        if (!ready[k] || (!ENVIRON["GRAIN_SHOT"] && (!t || ready[k]-t>0.01))) {
          print "Missing or late fit:", k
          bad++
        }
      }
      if (!ready["clean"] || scans<2 || bad) exit 1
    }' "$log"
done
