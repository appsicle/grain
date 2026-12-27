from pathlib import Path
import requests,concurrent.futures,json,sys
import os
project=os.environ.get('GRAIN_PAGES_PROJECT','getgrain')
base=f'https://{project}.pages.dev/'
if '--preview' in sys.argv:
 base=json.loads(Path('build/check.json').read_text())['url'].rstrip('/')+'/'
 assert base.startswith('https://') and base.endswith(f'.{project}.pages.dev/')
def check(path):
 rel=path.relative_to('web').as_posix()
 if rel=='index.html':rel=''
 if rel=='404.html':rel='missing-grain-file'
 r=requests.get(base+rel,timeout=40)
 if r.status_code!=(404 if rel=='missing-grain-file' else 200) or r.content!=path.read_bytes():return (rel,r.status_code,len(r.content),path.stat().st_size)
 if path.suffix=='.dmg':
  if r.headers.get('Content-Disposition')!='attachment; filename="Grain-0.9.dmg"' or r.headers.get('Content-Type','').split(';')[0]!='application/x-apple-diskimage':return (rel,'unexpected download headers')
 if path.suffix in ('.mp4','.dmg'):
  m=requests.get(base+rel,headers={'Range':'bytes=32-47'},timeout=12)
  if m.status_code!=206 or m.content!=r.content[32:48]:return (rel,'invalid media range',m.status_code,len(m.content))
 return None
with concurrent.futures.ThreadPoolExecutor(5) as pool:
 files=[f for f in Path('web').rglob('*') if f.is_file()]
 errors=[q for q in pool.map(check,files) if q]
 print(len(files),'files',len(errors),'errors',errors,flush=True)
 if errors:raise SystemExit(1)
