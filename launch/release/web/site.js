const $ = selector => document.querySelector(selector);
const $$ = selector => [...document.querySelectorAll(selector)];
const motion = matchMedia('(prefers-reduced-motion: reduce)');
const cinema = $('#cinema');
const film = $('#cinema video');
const viewer = $('#viewer');
const screen = $('.screen');
const demo = $('.screen video');
const pause = $('.pause');
const strip=[254,217,173,9,225,57,213,226,164,172,262,210,259,230,219,123,252,220,264,82,223,170,234,229,171];
let current=0;
let inView=false;
let userPaused=motion.matches;
let z=1;

let modalAnchor=null;
function openModal(dialog){
  // A centered dialog can scroll the underlying sticky page when the browser
  // moves focus. Freeze the scene until the dialog has fully closed.
  clearTimeout(settleTimer);
  autoMove=null;
  modalAnchor=dialog===viewer?0:Math.round(target);
  p=target=modalAnchor;
  dialog.showModal();
  schedule();
}
function showPhoto(id) {
  current=(strip.indexOf(id)+strip.length)%strip.length;
  const image=$('#viewer img');
  image.src='media/prints/'+strip[current]+'.webp';
  const title=strip[current]+'';
  image.alt=$('.print[data-id="'+title+'"] img')?.alt || 'After Hours, photo '+(current+1);
  $('output').textContent=String(current+1).padStart(2,'0')+'  /  '+strip.length;
  if (!viewer.open) openModal(viewer);
}
strip.forEach((n,i)=>{
  const b=document.createElement('button');
  b.setAttribute('aria-label','View photo '+(i+1));
  const img=new Image();
  img.alt='';
  img.src='media/strip/'+n+'.webp';
  b.append(img);
  b.onclick=()=>showPhoto(n);
  $('#reel').append(b);
});
function move(by) { showPhoto(strip[(current+by+strip.length)%strip.length]); }
$('#prev').onclick=()=>move(-1);
$('#nextPhoto').onclick=()=>move(1);
viewer.addEventListener('keydown',e=>{
  if(e.key==='ArrowRight'||e.key==='ArrowLeft'){
    e.preventDefault();
    move(e.key==='ArrowRight'?1:-1);
  }
});
const board=$('.board'), reset=$('.reset');
for (const print of $$('.print')) {
  let drag;
  let skip=false;
  print.onpointerdown=e=>{
    if(e.button!==0 || !e.isPrimary)return;
    skip=false;
    const b=print.getBoundingClientRect();
    drag={x:e.clientX,y:e.clientY,startX:parseFloat(print.style.getPropertyValue('--x'))||0,
      startY:parseFloat(print.style.getPropertyValue('--y'))||0,b};
    print.setPointerCapture(e.pointerId);
  };
  print.onpointermove=e=>{
    if(!drag || !e.isPrimary)return;
    const dx=e.clientX-drag.x,dy=e.clientY-drag.y;
    if(!skip && Math.hypot(dx,dy)<5)return;
    if(!skip) {
      print.style.zIndex=String(++z);
      print.classList.add('moving');
      reset.hidden=false;
      skip=true;
    }
    const rect=board.getBoundingClientRect();
    const bound=(v,min,max)=>Math.min(max,Math.max(min,v));
    const x=bound(dx,rect.left-drag.b.left-.15*drag.b.width,rect.right-drag.b.right+.12*drag.b.width);
    const y=bound(dy,rect.top-drag.b.top-.14*drag.b.height,rect.bottom-drag.b.bottom+.08*drag.b.height);
    print.style.setProperty('--x',drag.startX+x+'px');
    print.style.setProperty('--y',drag.startY+y+'px');
  };
  print.onlostpointercapture=()=>{drag=null;print.classList.remove('moving')};
  print.onclick=e=>{
    if(!skip || !e.detail)showPhoto(+print.dataset.id);
    skip=false;
  };
}
reset.onclick=()=>{
  for(const card of $$('.print'))card.removeAttribute('style');
  z=1;
  reset.hidden=true;
  schedule();
};
window.addEventListener('resize',()=>{if(!reset.hidden)reset.onclick()});
const chapters=[
 ['board','Drag a print. Flip it over. Pin your favorites.'],
 ['roll','Search by person, place, date or text in a photo.'],
 ['world','Spin the globe and zoom in on a trip.'],
 ['video','Clips play as you browse. Sound starts off.'],
 ['pin','Select a set and pin it to your board.'],
 ['pick','Compare a burst and keep your best shot.']
];
// One decoder for the six short previews. Each section starts at a keyframe.
// Use frame numbers so a loop never carries over to the next tab.
const starts=[0,149,323,547,654,833,968];
let chapter=0,monitor=0;
demo.loop=false;
function showStill(){
  screen.style.backgroundImage='url("media/'+chapters[chapter][0]+'.webp")';
  demo.style.opacity=0;
}
function jump(){
  if(demo.readyState>=1)demo.currentTime=(starts[chapter]+.1)/30;
}
function watchFrame(now,frame){
  monitor=0;
  const pos=(frame?.mediaTime??demo.currentTime)*30;
  if(!demo.seeking){
    if(pos>=starts[chapter+1]-1.25)jump();
    else if(pos>=starts[chapter]-.25)demo.style.opacity=1;
  }
  if(!demo.paused&&!demo.ended&&demo.requestVideoFrameCallback)monitor=demo.requestVideoFrameCallback(watchFrame);
}
function refreshDemo(){
  if(inView&&!userPaused&&!document.hidden&&!cinema.open&&!viewer.open){
    if(!demo.hasAttribute('src'))demo.src='media/demos.mp4';
    demo.play().catch(playState);
  }else demo.pause();
}
function playState(){
  pause.textContent=demo.paused?'▶':'Ⅱ';
  pause.setAttribute('aria-label',demo.paused?'Play demo':'Pause demo');
}
demo.onloadedmetadata=()=>{if(chapter)jump()};
demo.onseeked=()=>{
 const t=demo.currentTime*30;
 if(t>=starts[chapter]-.25&&t<starts[chapter+1])demo.style.opacity=1;
};
demo.onplay=()=>{
 playState();
 if(demo.requestVideoFrameCallback&&!monitor)monitor=demo.requestVideoFrameCallback(watchFrame);
};
if(!demo.requestVideoFrameCallback)demo.ontimeupdate=()=>watchFrame();
demo.onpause=playState;
demo.onended=()=>{jump();refreshDemo()};
pause.onclick=()=>{userPaused=!demo.paused;refreshDemo()};
document.addEventListener('visibilitychange',refreshDemo);
motion.addEventListener('change',()=>{userPaused=motion.matches;refreshDemo()});
const modes=$$('.modes button');
modes.forEach((b,i)=>b.onclick=()=>{
 if(i===chapter)return;
 chapter=i;
 const [src,copy]=chapters[i];
 modes.forEach(item=>item.setAttribute('aria-pressed',item===b?'true':'false'));
 showStill();
 demo.poster='media/'+src+'.webp';
 demo.setAttribute('aria-label',b.textContent+' demo');
 $('.feature').textContent=copy;
 jump();
 refreshDemo();
});
for(const button of $$('.watch'))button.onclick=()=>{
  openModal(cinema);
  refreshDemo();
  film.volume=.7;
  if(film.currentTime>0)film.currentTime=0;
  film.play().catch(()=>{});
};
for(const dialog of [viewer,cinema]){
  dialog.querySelector('.close').onclick=()=>dialog.close();
  dialog.onclick=e=>{if(e.target===dialog)dialog.close()};
  dialog.onclose=()=>{
    if(dialog===cinema&&!cinema.open)film.pause();
    if(!cinema.open&&!viewer.open&&modalAnchor!==null){
      const anchor=modalAnchor;
      modalAnchor=null;
      p=target=anchor;
      lastDirection=0;
      scrollRoot.scrollTo(0,anchor*limit);
      schedule();
    }
    refreshDemo();
  };
}
viewer.addEventListener('focusin',refreshDemo);
const rail=$('.filmstrip');
rail.scrollLeft=(rail.scrollWidth-rail.clientWidth)/2;

// One continuous move from the tabletop to the app. The prints are physical
// planes at different depths. Nothing runs once the scroll and pointer settle.
const table=$('#table'), intro=$('.intro'), tunnel=$('.tunnel'), inside=$('#inside');
const portal=$('#viewport'),track=$('#journey'), next=$('#enter'), haze=$('.depth');
const clamp=x=>Math.max(0,Math.min(1,x));
const ramp=(v,a,b)=>clamp((v-a)/(b-a));
const smooth=(v,a,b)=>{const t=ramp(v,a,b);return t*t*(3-2*t)};
const layers=[
 ['.lights',-14,-1.13,-.53,38,.035],
 ['.street',12,.94,-.62,32,.01],
 ['.friends',-5,.93,-.92,51,.18],
 ['.confetti',10,1,.49,73,.055],
 ['.smile',-13,-1,.73,90,0],
 ['.sticker',-10,-.82,.88,83,.085]
].map(([key,angle,vx,vy,depth,offset])=>({el:$(key),angle,vx,vy,depth,offset,key}));
const flights=[[-1,.08,230,-16],[1,-.17,173,11],[.14,1,9,6],[-.23,-1,219,8],
 [-1,-.19,217,-8],[1,.13,213,17],[-.21,.98,225,-9],[.26,-1,259,-13],
 [-1,.23,229,11],[1,-.02,82,-10],[.31,.96,172,10],[-.1,-1,220,2],
 [-1,-.03,262,-9],[1,.08,210,9]].map(([x,y,n,r],i)=>{
 const img=new Image();
 img.src='media/prints/'+n+'.webp';img.alt='';img.decoding='async';
 const el=document.createElement('div');el.className='fly';el.append(img);tunnel.append(el);
 return {x,y,r,el,offset:Math.floor(i/2)*.046+(i%2)*.013};
});
const scrollRoot=window;
// An unfinished move leaves two inert layers. Settle to an interactive screen
// after input stops, never while a finger is still touching the page.
let settleTimer=0, touching=false, lastDirection=0;
function settleSoon(){
 clearTimeout(settleTimer);
 if(autoMove || touching || cinema.open || viewer.open || target<=0 || target>=1)return;
 settleTimer=setTimeout(()=>{
  if(autoMove||touching||cinema.open||viewer.open)return;
  const threshold=lastDirection>0 ? .14 : lastDirection<0 ? .86 : .5;
  flyTo(target>=threshold,true);
 },190);
}
window.addEventListener('touchstart',()=>{touching=true;clearTimeout(settleTimer)},{passive:true});
for(const ev of ['touchend','touchcancel'])window.addEventListener(ev,e=>{
 touching=e.touches.length>0;if(!touching)settleSoon();
},{passive:true});
let p=0,target=0,mouseX=0,mouseY=0,mx=0,my=0,width=0,height=0,limit=0,raf=0,opening=1;
let aimX,aimY,view=false,autoMove=null;
const start=performance.now();
function measure() {
 width=portal.clientWidth;height=portal.clientHeight;limit=Math.max(1,track.offsetHeight-height);
 const b=board.getBoundingClientRect();
 aimX=width*.5-(b.left+b.width*.495);
 aimY=height*.5-(b.top+b.height*.51);
 target=modalAnchor??clamp(scrollRoot.scrollY/limit);
 schedule();
}
function schedule(){if(!raf)raf=requestAnimationFrame(tick)}
function pose(t,x,y) {
 const still=motion.matches;
 if(still){t=+(t>=.5);x=0;y=0;opening=1}
 const push=smooth(t,0,.32), arrive=smooth(t,.43,.92);
 const leave=smooth(t,.03,.245), tunnelOpacity=smooth(t,.298,.385)*(1-smooth(t,.72,.89));
 const atEnd=t>.81, ready=t>.56;
 $('header').style.opacity=1-tunnelOpacity*.84;
 if(ready!==view){
  view=ready;
  next.firstElementChild.textContent=ready?'Back to top':'Enter Grain';
  next.href=ready?'#top':'#inside';
  $('#top').classList.toggle('visiting',ready);
 }
 if(atEnd!==inView){inView=atEnd;refreshDemo()}
 if(inside.inert===atEnd) inside.inert=!atEnd;
 if(table.inert!==(t>.2))table.inert=t>.2;
 if(t<.5){
  table.style.visibility='visible';
  const a=1-leave;
  intro.style.opacity=a;
  intro.style.transform='translate3d('+(-width*.47*leave-x*4)+'px,'+(-y*5+20*(1-opening))+'px,0) scale('+(1-.24*leave)+')';
  rail.style.transform='perspective(900px) translate3d(0,'+195*leave+'px,'+(-450*leave)+'px) rotateX('+(65*leave)+'deg)';
  $('#reel').style.transform='translateX('+(-(leave*width*.26))+'px)';
  $('.peek').style.opacity=a;
  for(const {el,angle,vx,vy,depth,offset,key} of layers){
   const hero=key==='.friends',q=smooth(t,hero ? .255 : offset,.37+offset*.62);
   const appear=still?1:clamp(opening*1.45-depth*.003);
   const from=(1-appear)**3;
   const tx=x*depth*.32 + (hero?aimX*push:aimX*push*.38)+vx*width*(q*.83+from*.42);
   const ty=y*depth*.25 + (hero?aimY*push:aimY*push*.41)+vy*height*(q*.77+from*.34);
   const z=(hero?push*197:0)+q*402-from*290;
   const spin=angle*(hero?1-push:1)+vx*q*17+vy*from*24;
   const tilt=8*x+vx*q*39-vx*from*38;
   const pitch=-7*y-vy*q*38;
   const value='translate3d('+tx+'px,'+ty+'px,'+z+'px) rotateY('+tilt+'deg) rotateX('+pitch+'deg) rotateZ('+spin+'deg) scale('+(1+push*.25+q*.5)+')';
   el.style.setProperty('--flight',value);
   el.style.setProperty('--spark',48+x*30+y*12+t*80+'%');
   el.style.opacity=(1-smooth(q,.65,1))*smooth(appear,0,.42);
  }
 }else table.style.visibility='hidden';
 haze.style.opacity=.9*tunnelOpacity+arrive*.28;
 haze.style.transform='translate3d('+(-x*42)+'px,'+(-y*30)+'px,0)';
 tunnel.style.visibility=tunnelOpacity>0?'visible':'hidden';
 if(tunnelOpacity>0){

  for(const {x:dx,y:dy,r,el,offset} of flights){
   const u=(t-.21-offset)/.33;
   const alpha=smooth(u,-.44,.05)*(1-smooth(u,.79,1.04))*tunnelOpacity;
   el.style.opacity=alpha;
   if(!alpha)continue;
   const z=-1360+u*2190;
   const X=dx*(width*.44+42)+x*51;
   const Y=dy*(height*.53+26)+y*43;
   el.style.transform='translate3d(calc(-50% + '+X+'px),calc(-50% + '+Y+'px),'+z+'px) rotateY('+(-dx*39+x*6)+'deg) rotateX('+(dy*33-y*6)+'deg) rotateZ('+(r+8*u)+'deg)';
  }
 }
 const dock=smooth(t,.66,.91);
 inside.style.visibility=t>.235?'visible':'hidden';
 if(t>.235) {
  inside.style.opacity=smooth(t,.235,.52);
  const land=1-arrive;
  screen.style.transform='translate3d('+(-x*32*land)+'px,'+(land*height*.035-y*16*land)+'px,'+(-1220*land)+'px) rotateX('+(land*13)+'deg) rotateY('+(-land*14)+'deg) rotateZ('+(-land*6)+'deg) scale('+(1-land*.77)+')';
  for(const el of [$('.product h2'),$('.modes'),$('.feature')]){
    el.style.opacity=dock;
    el.style.transform='translateY('+((1-dock)*(el.classList.contains('feature')?52:-52))+'px)';
  }
 }
}
let last=0;
function tick(now){
 raf=0;
 if(autoMove) {
   const u=clamp((now-autoMove.at)/autoMove.ms);
   const k=.5-Math.cos(u*Math.PI)*.5;
   scrollRoot.scrollTo(0,(autoMove.from+(autoMove.to-autoMove.from)*k)*limit);
   target=clamp(scrollRoot.scrollY/limit);
   if(u===1){autoMove=null;lastDirection=0;}
 }
 const d=last?Math.min(50,now-last):16;last=now;
 const damp=1-Math.exp(-d/71);
 mx+=(mouseX-mx)*damp;my+=(mouseY-my)*damp;
 p+= (target-p)*(motion.matches?1:1-Math.exp(-d/47));
 if(Math.abs(target-p)<.0003)p=target;
 opening=motion.matches?1:clamp((now-start)/795);
 pose(p,mx,my);
 if(autoMove || p!==target || Math.abs(mx-mouseX)>.001 || Math.abs(my-mouseY)>.001 || opening<1)schedule();
}
function flyTo(end,settling=false){
 clearTimeout(settleTimer);
 const length=settling?820:1360;
 autoMove={from:target,to:+end,at:performance.now(),ms:motion.matches?1:Math.max(190,length*Math.abs(+end-target))};
 schedule();
}
for(const b of [next,$('.peek'),$('.brand')])b.onclick=e=>{
 e.preventDefault();flyTo(b===next?!view:b!==$('.brand'));
};
for(const event of ['wheel','touchstart','keydown'])window.addEventListener(event,()=>{autoMove=null},{passive:true});
scrollRoot.addEventListener('scroll',()=>{
 if(modalAnchor!==null)return;
 const to=clamp(scrollRoot.scrollY/limit);
 if(to!==target&&!autoMove)lastDirection=Math.sign(to-target);
 target=to;schedule();settleSoon();
},{passive:true});
window.addEventListener('pointermove',e=>{
 if(e.pointerType==='touch'||motion.matches||cinema.open||viewer.open||p>=.93)return;
 mouseX=e.clientX/width*2-1;mouseY=e.clientY/height*2-1;schedule();
},{passive:true});
document.documentElement.addEventListener('pointerleave',()=>{mouseX=mouseY=0;schedule()});
motion.addEventListener('change',measure);
new ResizeObserver(measure).observe(portal);
measure();p=target;
document.fonts.ready.then(measure);
window.addEventListener('pageshow',()=>{
 const jump=location.hash==='#inside'?1:Math.round(clamp(scrollRoot.scrollY/limit));
 scrollRoot.scrollTo(0,jump*limit);
 p=target=jump;
 schedule();
});
playState();
