from pathlib import Path
from base64 import b64encode
import sys
data=b64encode(Path(sys.argv[1]).read_bytes()).decode()
Path('preview.html').write_text("""<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><style>body{margin:0}video{display:block;width:100%;height:auto;aspect-ratio:1440/920;border-radius:var(--radius);object-fit:cover}</style></head><body><video playsinline autoplay loop muted aria-label="Scroll through the prints into Grain" poster="capture/home1440.jpg" src="data:video/mp4;base64,"""+data+""""></video><script>const player=document.querySelector('video');if(matchMedia('(prefers-reduced-motion: reduce)').matches){player.autoplay=false;player.pause();player.controls=true;}</script></body></html>""")
