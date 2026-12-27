from pathlib import Path
import oxipng
from PIL import Image
import numpy as np
src=Path('.')
Path('packed').mkdir(exist_ok=True)
for f in sorted(src.glob("*_*.png"),key=lambda f:-f.stat().st_size):
 p=Path('packed')/f.name
 oxipng.optimize(f,p,level=3,optimize_alpha=False)
 assert np.array_equal(np.array(Image.open(f).convert('RGBA')),np.array(Image.open(p).convert('RGBA')))
 print(f.name,f.stat().st_size-p.stat().st_size,flush=True)
