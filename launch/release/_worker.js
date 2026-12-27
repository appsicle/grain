const sizes={"/Grain-0.9.dmg": 25541577, "/grain.mp4": 24035485, "/media/board.mp4": 1110362, "/media/demos.mp4": 10875886, "/media/pick.mp4": 1103784, "/media/pin.mp4": 2258076, "/media/roll.mp4": 3272873, "/media/video.mp4": 887248, "/media/world.mp4": 2247347};
// Support video seeking and download resumes on Pages.
export default {
 async fetch(request,env) {
  const url=new URL(request.url);
  const installer=url.pathname==='/Grain-0.9.dmg';
  const range=request.headers.get('Range');
  // Read the full representation even if the client is resuming a download.
  // The upstream static file service doesn't consistently handle ranges.
  const source=new Request(request);
  for(const name of ['Range','If-Range','If-None-Match','If-Modified-Since']) source.headers.delete(name);
  const asset=await env.ASSETS.fetch(source);
  if(asset.status!==200)return asset;
  const headers=new Headers(asset.headers);
  if(installer){
   headers.set('Content-Type','application/x-apple-diskimage');
   headers.set('Content-Disposition','attachment; filename="Grain-0.9.dmg"');
   headers.set('X-Content-Type-Options','nosniff');
  }
  headers.set('Accept-Ranges','bytes');
  const total=Number(headers.get('Content-Length')) || sizes[url.pathname];
  if(request.method==='HEAD')return new Response(null,{headers});
  if(request.method!=='GET'||!asset.body)return asset;
  const m=/^bytes=(\d*)-(\d*)$/.exec(range||'');
  if(!total||!m||(!m[1]&&!m[2])||(request.headers.has('If-Range')&&request.headers.get('If-Range')!==headers.get('ETag'))){
   return new Response(asset.body,{headers});
  }
  const start=m[1]?Number(m[1]):Math.max(0,total-Number(m[2]));
  const end=m[1]&&m[2]?Math.min(total-1,Number(m[2])):total-1;
  if(start>end||start>=total){
   asset.body.cancel().catch(()=>{});
   return new Response(null,{status:416,headers:{'Content-Range':'bytes */'+total}});
  }
  const length=end-start+1;
  headers.set('Content-Range','bytes '+start+'-'+end+'/'+total);
  headers.set('Content-Length',String(length));
  if(length===total)return new Response(asset.body,{headers,status:206});
  const reader=asset.body.getReader();
  let pos=0;
  const slice=new ReadableStream({
   async pull(controller){
    while(pos<=end){
     const {value,done}=await reader.read();
     if(done){controller.error(new Error('Short media file'));return;}
     const at=pos;pos+=value.length;
     if(pos<=start)continue;
     controller.enqueue(value.subarray(Math.max(0,start-at),Math.min(value.length,end+1-at)));
     if(pos>end){controller.close();await reader.cancel();}
     return;
    }
   },
   cancel(reason){return reader.cancel(reason)}
  });
  const out=new FixedLengthStream(length);
  slice.pipeTo(out.writable).catch(()=>{});
  return new Response(out.readable,{headers,status:206});
 }
};
