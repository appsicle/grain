"""Fail on missing/duplicate frames, previews, wrong assets or stalled playback."""
import csv
import sys
from collections import defaultdict
from statistics import median

photos = 'photo_open photo_next photo_next2 photo_reverse photo_return photo_after_video'.split()
videos = 'video_open video_adjacent video_adjacent2 video_reverse'.split()
expected = {(a, 'fit'): (1536, 1152) for a in photos}
expected['detail', 'photo'] = (4032, 3024)
expected.update({(a, k): (3840, 2160) for a in videos for k in ['video', 'moving']})

direct = {('direct_photo', 'fit'): (1536, 1152), ('direct_video','video'): (3840,2160),
        ('direct_video','moving'): (3840,2160)}

def read(path):
    wanted = direct if "-direct-" in path else expected
    found = {}
    with open(path) as log:
        for line in log:
            if line.startswith('FAILED'):
                raise ValueError(line)
            if not line.startswith('MEDIA '):
                continue
            _, label, kind, w, h, ms = line.split()
            key = (label, kind)
            if key in found or wanted.get(key) != (int(w), int(h)) or not 0 < float(ms) < 30000:
                raise ValueError(f'{path} unexpected result {line}')
            found[key] = float(ms)
    if wanted.keys() != found.keys():
        raise ValueError(f'{path} missing {wanted.keys() - found.keys()}')
    for a in (videos if wanted is expected else ["direct_video"]):
        if found[a,'moving'] < found[a,'video']:
            raise ValueError(f'{path} inconsistent video timing')
    return found

if __name__ == '__main__':
    rows = defaultdict(list)
    for path in sys.argv[1:]:
        for key, ms in read(path).items():
            rows[key].append(ms)
    out = csv.writer(sys.stdout)
    out.writerow(['action','milestone','width','height','samples','median_ms','max_ms'])
    dimensions = {**direct, **expected}
    for key, times in rows.items():
        out.writerow([*key, *dimensions[key], len(times), median(times), max(times)])
