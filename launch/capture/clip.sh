#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p work
cd work
export PATH="$HOME/.blood/bin:/opt/homebrew/bin:$PATH"
cp -R ../../../{*.blood,native,assets} .
python3 ../record.py
python3 ../clip.py
blood build grain.main --release --opt 3 -o run
MOV=video GRAIN_DEV="$PWD/stills" GRAIN_MAGNET=1 GRAIN_SHOT=1 GRAIN_MUTE=1 GRAIN_SCRIPT="wait 18;button 95;wait 45;button 88;wait 38;key 124;wait 185;key 53;wait 32" GRAIN_TRACE=1 ./run 2> video.log
grep -E '^ACTION|^PLAYER' video.log
