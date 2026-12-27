set -e
for v in board pin pick roll world;do
 ffmpeg -v error -y -i public/media/$v.mp4 -vf 'fps=2,scale=236:-2,tile=5x4:margin=2:padding=2:color=0x232427' -frames:v 1 capture/$v.jpg
done
