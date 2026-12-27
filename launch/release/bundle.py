from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from os import replace
folder=Path(__file__).resolve().parent
temp=folder/'build'/'Grain-public.tmp'
with ZipFile(temp,'w',compression=ZIP_DEFLATED,compresslevel=1) as z:
 for file in sorted((folder/'web').rglob('*')):
  if file.is_file(): z.write(file, 'Grain-After-Hours/'+file.relative_to(folder/'web').as_posix())
with ZipFile(temp) as z:
 assert z.testzip() is None
 print(len(z.namelist()),'release files verified')
replace(temp,folder/'Grain-public.zip')
