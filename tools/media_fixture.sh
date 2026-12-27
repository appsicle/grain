#!/bin/sh
# Generate distinct local sources with ffmpeg. No access to the Photos library.
set -eu
cd "$(dirname "$0")/.."
mkdir -p out
stage=$(mktemp -d out/media.XXXXXX)
trap 'rm -rf "$stage"' EXIT
test ! -e out/media-fixture || { echo "out/media-fixture already exists"; exit 1; }
for i in 0 1 2 6 7; do
  ffmpeg -v error -f lavfi -i "testsrc2=size=4032x3024:rate=1,noise=alls=8:all_seed=$i,hue=h=$((i*30))" \
    -frames:v 1 -q:v 3 "$stage/$i.jpg"
done
for i in 3 4 5; do
  ffmpeg -v error -f lavfi -i "testsrc2=size=3840x2160:rate=30,hue=h=$((i*60))" -t 3 -an \
    -pix_fmt yuv420p -c:v libx264 -threads 4 -preset veryfast -crf 27 -movflags +faststart "$stage/$i.mp4"
done
for i in 0 1 2 3 4 5 6 7; do
  printf '%s\t0\t0\t' "$((1700000000+i*50))"
  case $i in
    3|4|5) printf '3840\t2160\t32\t0\t0\t%s.mp4\t3\n' "$i";;
    *) printf '4032\t3024\t0\t0\t0\t%s.jpg\t0\n' "$i";;
  esac
done > "$stage/list.tsv"
mv "$stage" out/media-fixture
