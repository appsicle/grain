#!/bin/bash
set -e
mkdir -p release/web/media/{prints,strip}
for n in 226 213 173 230 9 217 210 220 225 262 254 259 219 52 264 234 82 57 172 170 223 229 123 30 252 59 164 171;do
 if test -s public/prints/p$n.jpg;then
  ffmpeg -v error -threads 2 -y -i public/prints/p$n.jpg -vf "scale='min(1280,iw)':'min(1280,ih)':force_original_aspect_ratio=decrease" -frames:v 1 -c:v libwebp -quality 88 -threads 2 release/web/media/prints/$n.webp
  ffmpeg -v error -threads 2 -y -i public/prints/p$n.jpg -vf 'scale=240:240:force_original_aspect_ratio=increase,crop=240:240' -frames:v 1 -c:v libwebp -quality 80 -threads 2 release/web/media/strip/$n.webp
 fi
done
ffmpeg -v error -y -i public/media/connect.png -frames:v 1 -c:v libwebp -quality 94 release/web/media/connect.webp
for item in board:34:0.91:5.0 roll:183:1.8:5.79 pin:101:1.39:5.95 world:47:1.15:7.47 pick:59:1.22:4.5 video:104:1.71:3.58; do
 IFS=: read -r v f start dur <<BLOCK
$item
BLOCK
 ffmpeg -v error -y -i public/rolls/$v-$f.jpg -vf scale=1680:-2 -frames:v 1 -c:v libwebp -quality 91 -threads 3 release/web/media/$v.webp
 ffmpeg -v error -y -threads 3 -ss $start -i public/media/$v.mp4 -an -t $dur -vf 'scale=1440:-2' -c:v libx264 -threads 4 -preset veryfast -crf 20 -movflags +faststart release/web/media/$v.mp4
done
