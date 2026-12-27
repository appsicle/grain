#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p work
cd work
export PATH="$HOME/.blood/bin:/opt/homebrew/bin:$PATH"
cp -R ../../../{*.blood,native,assets} .
python3 ../record.py
python3 ../demo.py
blood build grain.main --release --opt 3 -o run
for v in board world roll pin pick;do
 echo $v
 MOV=$v GRAIN_DEV="$PWD/stills" GRAIN_MAGNET=1 GRAIN_SHOT=1 GRAIN_MUTE=1 GRAIN_SCRIPT="$(cat $v.script)" GRAIN_TRACE=1 ./run 2>$v.log
 grep -E '^ACTION|record' $v.log |cut -d' ' -f1-3 >$v.time
done
