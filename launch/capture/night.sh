#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p work
cd work
export PATH="$HOME/.blood/bin:/opt/homebrew/bin:$PATH"
cp -R ../../../{*.blood,native,assets} .
python3 ../record.py
python3 ../clip.py
python3 ../demo.py
blood build grain.main --release --opt 3 -o run
echo "wait 18;button 95;wait 45;button 88;wait 38;key 124;wait 185;key 53;wait 32" > video.script
mkdir -p take3
for v in board roll pin world pick video;do
 echo $v
 MOV=take3/$v GRAIN_DEV="$PWD/night" GRAIN_MAGNET=1 GRAIN_SHOT=1 GRAIN_MUTE=1 GRAIN_SCRIPT="$(cat $v.script)" GRAIN_TRACE=1 ./run 2>take3/$v.log
 grep -E '^ACTION|record|PLAYER' take3/$v.log |cut -d' ' -f1-3 >take3/$v.time
done
