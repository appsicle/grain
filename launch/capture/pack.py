from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
with ZipFile("Grain-After-Hours.zip","w",compression=ZIP_DEFLATED,compresslevel=1) as f:
 for p in sorted(Path('release/web').rglob('*')):
  if p.is_file(): f.write(p, "Grain-After-Hours/"+p.relative_to('site').as_posix())
with ZipFile("Grain-After-Hours.zip") as f:
 assert f.testzip() is None
 print(len(f.namelist()),'files OK')
