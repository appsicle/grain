#!/bin/bash
# Decode the six silent clips referenced in src/index.jsx, starting at frame zero.
set -euo pipefail
mkdir -p public/night
for v in 5 10 24 38 45 49; do
  ffmpeg -v error -y -threads 4 -i "select/raw/v$v.mp4" -an \
    -vf 'fps=30,scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080' \
    -frames:v 60 -threads 4 -q:v 2 -start_number 0 "public/night/v$v-%d.jpg"
done
