set -e
for v in "$@"; do
 ffmpeg -v error -y -threads 3 -i public/media/$v.mp4 -q:v 1 -start_number 0 -threads 3 public/rolls/$v-%d.jpg
done
