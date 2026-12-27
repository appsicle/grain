"""Upload assets to Pages, then publish the resulting manifest with the cf CLI."""
from pathlib import Path
import subprocess,os,sys,json,base64,mimetypes,concurrent.futures
from blake3 import blake3
import requests
root=Path(__file__).resolve().parent
os.chdir(root)
web=root/'web'
project=os.environ['GRAIN_PAGES_PROJECT']
acct=os.environ['CLOUDFLARE_ACCOUNT_ID']
token=os.environ['CLOUDFLARE_API_TOKEN']
Path('build').mkdir(exist_ok=True)
def cf(*args):
 return json.loads(subprocess.check_output(['cf',*args],text=True))
who=cf('auth','whoami')
assert who['authenticated'] and any(a['id']==acct for a in who['accounts'])
# Supply correct lengths when Pages streams an object without Content-Length.
streams={'/'+f.relative_to(web).as_posix():f.stat().st_size for f in sorted(web.rglob('*')) if f.suffix in {'.mp4','.dmg'}}
worker=Path('_worker.js')
head,rest=worker.read_text().split('\n',1)
assert head.startswith('const sizes=')
worker.write_text('const sizes='+json.dumps(streams)+';\n'+rest)
Path('_routes.json').write_text(json.dumps(dict(version=1,include=list(streams),exclude=[])))
files={}
manifest={}
for f in sorted(web.rglob('*')):
 if f.is_dir():continue
 suffix=f.suffix[1:]
 assert not f.is_symlink() and f.stat().st_size<25*1024**2 and suffix in {'dmg','mp4','webp','jpg','css','woff2','html','svg','txt','js','png','xml'},f.name
 name='/'+f.relative_to(web).as_posix()
 key=blake3(base64.b64encode(f.read_bytes())+suffix.encode()).hexdigest()[:32]
 files[key]=f
 manifest[name]=key
if '--stage' not in sys.argv:
 assert all(k in manifest for k in ['/index.html','/grain.mp4','/Grain-0.9.dmg','/style.css','/site.js','/grain-icon.png','/appcast.xml'])
 subprocess.run([sys.executable,'check_update.py',*sys.argv[1:]],check=True)
 assert (web/'index.html').read_text().count('href="Grain-0.9.dmg"')==2
 assert Path('build/checked.sha256').is_file()
 subprocess.run(['sha256sum','-c','build/checked.sha256'],check=True)
# cf pages deployments create accepts a manifest. Its CLI has no command for the
# binary asset uploads, so use the Pages upload API with a project-scoped JWT.
def request(url,token,data=None):
 r=requests.request('GET' if data is None else 'POST','https://api.cloudflare.com/client/v4/'+url,json=data,headers={'Authorization':'Bearer '+token},allow_redirects=False,timeout=110)
 if not r.ok:raise RuntimeError((url,r.status_code))
 j=r.json()
 if not j.get('success'):raise RuntimeError((url,j['errors']))
 return j.get('result')
jwt=request('accounts/'+acct+'/pages/projects/'+project+'/upload-token',token)['jwt']
missing=request('pages/assets/check-missing',jwt,{'hashes':list(files)})
batches=[];batch=[];total=0
for k in missing:
 size=files[k].stat().st_size
 if batch and total+size>16*1024*1024:batches.append(batch);batch=[];total=0
 batch.append(k);total+=size
if batch:batches.append(batch)
def upload(keys):
 payload=[]
 for k in keys:
  f=files[k]
  mime={'.dmg':'application/x-apple-diskimage','.js':'application/javascript','.woff2':'font/woff2','.webp':'image/webp'}.get(f.suffix,mimetypes.guess_type(f.name)[0])
  assert mime
  payload.append(dict(key=k,value=base64.b64encode(f.read_bytes()).decode('ascii'),metadata={'contentType':mime},base64=True))
 request('pages/assets/upload',jwt,payload)
with concurrent.futures.ThreadPoolExecutor(3) as pool:list(pool.map(upload,batches))
request('pages/assets/upsert-hashes',jwt,{'hashes':list(files)})
print('Uploaded',len(missing),'of',len(files),'assets',flush=True)
if '--stage' in sys.argv:sys.exit()
branch='main' if '--live' in sys.argv else 'check'
args=['pages','deployments','create',project,'--worker-js','_worker.js','--routes-json','_routes.json','--branch',branch,'--manifest',json.dumps(manifest,separators=(',',':'))]
cf(*args,'--dry-run')
res=cf(*args)
print(res['url'],res['environment'])
Path('build/'+branch+'.json').write_text(json.dumps(res))
