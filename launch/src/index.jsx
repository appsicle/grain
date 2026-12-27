import React from 'react';
import {AbsoluteFill,Composition,Img,registerRoot,staticFile,useCurrentFrame,useVideoConfig,Sequence,interpolate} from 'remotion';
import {Audio} from '@remotion/media';

const blue='#1043ff',ice='#e2edff',black='#080c17',red='#ff3b20',white='#fff',metal='linear-gradient(127deg,#8293b2,#f8fbff 17%,#c9deff 42%,#ecedff 54%,#c0e1fb 66%,#8dacec 87%,#eaf3ff)';
const chrome='linear-gradient(178deg,#f9ffff 4%,#9ebcff 20%,#edf6ff 40%,#5974ad 48%,#061149 49%,#072dd5 62%,#759cfe 77%,#fff 91%)';
const S=staticFile, fill={position:'absolute',inset:0}, center={...fill,display:'flex',alignItems:'center',justifyContent:'center'},PI=Math.PI;
const range=(n)=>Array.from({length:n},(_,i)=>i);
const clamp=(x)=>Math.min(1,Math.max(0,x));
const prog=(x,a=0,b=1)=>interpolate(x,[a,b],[0,1],{extrapolateLeft:'clamp',extrapolateRight:'clamp'});
const ease=x=>1-(1-clamp(x))**4, smooth=x=>.5-.5*Math.cos(clamp(x)*PI);
const mix=(x,y,t)=>x+(y-x)*t;
const pop=(x)=>1-Math.cos(Math.max(0,x)*.41)*Math.exp(-Math.max(0,x)*.23);
const tr=(x=0,y=0,r=0,s=1)=>'translate('+x+'px,'+y+'px) rotate('+r+'deg) scale('+s+')';
const photos=[226,213,210,173,225,9,217,123,164,230,219,261,262,220,254,259,213,229,259,172,48,234,163,212,57,227,63,56,183,230,135,166];
const frame=(v,n)=>'rolls/'+v+'-'+Math.round(n)+'.jpg';
const pic=n=>'prints/p'+n+'.jpg';
function Art({src,style,...etc}){
 if (process.env.REMOTION_SAMPLE === '1') {
  src=src.startsWith('rolls/world')?'demo-globe.jpg':/^(prints|night)\//.test(src)?'demo-earth.jpg':'demo-board.jpg';
 }
 return <Img src={S(src)} style={{width:'100%',height:'100%',objectFit:'cover',display:'block',...style}} {...etc}/>}
function Photo({n,z=1,x=0,y=0}){return <Art src={pic(n)} style={{...fill,transform:tr(x,y,0,z)}}/>}
function Clip({v,f,z=1}){return <Art src={'night/v'+v+'-'+Math.floor(Math.min(59,Math.max(0,f)))+'.jpg'} style={{...fill,transform:tr(0,0,0,z)}}/>}
function Mono({children,style}){return <div style={{fontFamily:'Code',fontSize:25,letterSpacing:'0.03em',whiteSpace:'nowrap',...style}}>{children}</div>}
function Label({children,f,x=74,y=70,r=-3,size=83,c=blue,bg='white'}){
 const a=pop(f);
 return <div style={{position:'absolute',top:y,left:x,padding:'7px 25px 13px',borderRadius:20,fontWeight:860,background:bg,fontSize:size,lineHeight:1,letterSpacing:'-.058em',color:c,transform:tr(10*(1-a),70*(1-a),r+(1-a)*10,a),boxShadow:'0 5px 0 #0002, 0 12px 34px #05082740',whiteSpace:'nowrap'}}>{children}</div>
}
function Logo({f,s=1,dark=false}){
 return <div style={{display:'flex',alignItems:'center',gap:58,transform:'scale('+s+')'}}>
  <div style={{display:'flex',gap:21,transform:'skewX(-20deg)'}}>{range(3).map(i=><div key={i} style={{width:54,height:205,background:dark?white:blue,borderRadius:4,transform:tr(0,-350*(1-pop(f-2*i))),opacity:clamp((f-i*2)/3)}}/>)}</div>
  <div style={{fontWeight:870,fontSize:300,letterSpacing:'-.078em',color:dark?white:black,marginTop:-17,transform:tr(0,120*(1-ease((f-2)/10))),opacity:clamp((f-2)/6)}}>Grain</div>
 </div>
}
function Head({children,f,sz=244,x=0,y=0,slant=0,foil=false,color=white}){
 return <div style={{...center,transform:tr(x,y,slant,1+.08*(1-ease(f/9)))}}>
  <div style={{fontSize:sz,fontWeight:920,letterSpacing:'-.073em',lineHeight:1.09,whiteSpace:'nowrap',padding:'0 .11em .08em .05em',...(foil?{backgroundImage:chrome,WebkitBackgroundClip:'text',WebkitTextFillColor:'transparent',WebkitTextStroke:'4px #f0fdff',filter:'drop-shadow(0 6px 0 #1230ac) drop-shadow(0 13px 13px #030d4b7d)',transform:'skewX(-9deg)'}:{color})}}>{children}</div></div>
}
function Print({n,x=0,y=0,r=0,s=1,w=630,h=720,index=0,style={}}){
 return <div style={{position:'absolute',left:960-w/2,top:540-h/2,width:w,height:h,transform:tr(x,y,r,s),background:'#fbfcff',padding:'16px 16px 57px',boxShadow:'0 2px 1px #b8bdda,0 8px 13px #030c283d,0 32px 42px #07133d4f',borderRadius:4,...style}}>
 <Art src={pic(n)}/><div style={{position:'absolute',bottom:15,left:18,right:18,display:'flex',justifyContent:'space-between',alignItems:'center'}}><Mono style={{fontSize:22,color:black}}>G   /   {String(index+1).padStart(3,'0')}</Mono><div style={{width:109,height:28,background:'repeating-linear-gradient(90deg,#102041 0 3px,transparent 3px 6px,#102041 6px 7px,transparent 7px 9px,#102041 9px 13px,transparent 13px 15px)'}}/></div></div>
}
function Window({v,n,z=1,x=0,y=0,r=0,tilt=0,style={}}){
 return <div style={{position:'absolute',left:245,top:60,width:1430,height:961,borderRadius:30,overflow:'hidden',boxShadow:'0 0 0 1.6px #fff9,0 30px 68px #0211405c,0 8px 15px #02093a40',transform:'perspective(2800px) '+tr(x,y,r,z)+' rotateY('+tilt+'deg)',...style}}>
 <Art src={frame(v,n)}/></div>
}
function Star({x,y,f,size=205,color=red,type=0}){
 return <svg width={size} height={size} viewBox="-110 -110 220 220" style={{position:'absolute',left:x,top:y,overflow:'visible',transform:tr(0,0,f*1.4-20,pop(f)),filter:'drop-shadow(0 6px 4px #03123350)'}}>
 <polygon points={range(26).map(i=>{let t=i*PI/13,r=i%2?67:102;return [r*Math.sin(t),r*Math.cos(t)].join(',')}).join(' ')} stroke="white" strokeLinejoin="round" strokeWidth={8} fill={color}/>
 <path strokeLinecap="round" strokeWidth="9" fill="none" stroke="white" d="M-19 -19v14 M19 -19v14 M-37 12 Q0 56 37 12"/></svg>
}
function Cursor({x,y,f}){
 return <svg style={{position:'absolute',left:x,top:y,filter:'drop-shadow(0 5px 7px #04052280)',transform:'scale('+(1-.24*Math.exp(-((f-5)**2)/9))+')',transformOrigin:'top left'}} width="81" height="91" viewBox="0 0 81 91">
 {f<15&&f>=5?<circle cx="5" cy="5" r={(f-5)*6} fill="none" stroke="#2058ff" strokeWidth={5} opacity={(15-f)/10}/>:null}
 <path fill="#070c18" stroke="white" strokeWidth="4" strokeLinejoin="round" d="M4 4L12 71L30 54L44 83L58 76L43 48L68 46Z"/></svg>
}
function Strip({f,y,r=0,sign=1}){
 return <div style={{position:'absolute',top:y,left:-562,width:3500,height:232,padding:'17px 0',display:'flex',gap:8,transform:tr(-(f*sign*17)%700,0,r),background:'#0a0c12'}}>{range(15).map(i=><Art key={i} src={pic(photos[(i*3+(sign<0?4:0))%photos.length])} style={{width:238,flexShrink:0,borderRadius:4}}/>)}</div>
}
function Intro({f}){
 if(f<24)return <>
  <Clip v={f<12?24:f<18?10:38} f={f<12?f:2*f} z={1.18-.12*ease(f%12/12)}/>
  <div style={{...fill,background:'#0002'}}/><Head f={f%12} sz={f<12?460:415} slant={-4} foil={f>=12}>{f<12?'LAST':'NIGHT'}</Head>
  <Mono style={{position:'absolute',top:55,left:66,color:white}}>● REC &nbsp; 02:16 AM</Mono>
  <Mono style={{position:'absolute',bottom:52,right:65,color:white}}>GRAIN   /   01</Mono>
 </>;
 if(f<48)return <>
  <Photo n={[226,173,217,230,9,213,210,226][Math.floor((f-24)/3)]} z={1.04+.05*(f%3)}/>
  <div style={{...fill,background:'linear-gradient(0deg,#05091577,transparent 22%)'}}/>
  <Mono style={{position:'absolute',bottom:55,left:69,color:white}}>IMG_0{438+Math.floor((f-24)/3)}.JPG</Mono>
 </>;
 if(f<72){
  const t=f-48;
  return <div style={{...fill,background:blue}}>
  {range(8).map(i=>{let a=pop(t-i*1.84);return <Print key={i} n={[217,173,252,9,225,210,213,226][i]} index={i} w={795} h={790} r={[-18,13,-11,9,-6,5,-9,-3][i]+(1-a)*18} s={.88+i*.017} x={(i%2?1:-1)*(1250*(1-a)+i*5)} y={100*(1-a)}/>})}
  <Star x={1240} y={690} f={t-9}/><Label f={t-4} x={246} y={145} size={89} r={-8}>ALL OF IT.</Label>
  </div>
 }
 return <div style={{...center,background:metal}}><Logo f={f-72} s={1+(f-72)*.002}/><Strip f={f} y={-100} r={-3}/><Strip f={f} sign={-1} y={945} r={-3}/></div>
}
function Sources({f}){
 const t=ease(f/13),push=smooth((f-13)/8)-smooth((f-42)/9);
 if(f>=66)return <div style={{...center,background:blue}}>
  <Strip f={f} y={-25} r={-4}/><Strip f={f} sign={-1} y={855} r={-4}/>
  <Head f={f-66} foil sz={245} slant={-4}>ONE LIBRARY.</Head>
 </div>
 const y=Math.max(0,Math.min(2,Math.floor((f-18)/9)));
 return <div style={{...fill,background:metal}}>
  <div style={{position:'absolute',width:1500,height:681,top:199,left:210,transform:tr(-426*push,650*(1-t)+(180-(y*176))*push,-4*(1-t),(.68+t*.32)+.48*push),borderRadius:36,overflow:'hidden',boxShadow:'0 46px 103px #0a17625e,0 8px 20px #21335a50'}}>
  <Art src={f>=45?'media/linked.png':'media/connect.png'}/>
  {f>=18&&f<45?<div style={{position:'absolute',borderRadius:30,left:603,width:846,top:148+y*123,height:123,border:'5px solid '+blue,boxShadow:'0 0 0 2000px #07102e2a'}}/>:null}
  </div>
  {f>=45?<Cursor x={1525+160*(1-ease((f-45)/9))} y={796+66*(1-ease((f-45)/9))} f={f-53}/>:null}
 </div>
}
function Magnet({f}){
 let a=ease(f/12),z=.92+.12*a+.42*smooth((f-30)/19);
 let n=f<48?mix(21,83,f/48):mix(85,131,(f-48)/48);
 let u=smooth((f-9)/33);
 return <div style={{...fill,background:metal}}>
 <Window v="board" n={n} z={z} x={230*(1-a)-265*smooth((f-30)/19)} y={-10} r={-7*(1-a)} tilt={-18*(1-a)}/>
 {f<49?<><Label f={f-1} x={96} y={120} size={107} r={-5}>Drag.</Label>
 <Cursor f={f} x={985+220*u-147*smooth((f-30)/19)} y={520-40*u-75*Math.sin(u*PI)}/></>:<><Label f={f-48} x={76} y={753} size={114} c={white} bg={blue} r={4}>Flip.</Label><Star f={f-53} x={1519} y={145} size={194}/></>}
 </div>
}
function Browse({f}){
 if(f>=66){
  const i=Math.min(5,Math.floor((f-66)/5));
  return <><Photo n={[226,9,213,217,173,210][i]} z={1.03+.026*((f-66)%5)}/><div style={{...fill,background:'linear-gradient(0deg,#0505189e,transparent 30%)'}}/><Mono style={{position:'absolute',bottom:55,left:77,color:white}}>▶▶ &nbsp; {i+1} / 06</Mono></>
 }
 const t=smooth(f/19);return <div style={{...fill,background:metal}}>
 <Window v="board" n={129+f*1.58} z={1.45-t*.36+.5*smooth((f-53)/15)} x={-230*(1-t)} />
 <Label f={f-10} x={80} y={87} r={-4} size={86} bg={blue} c={white}>Hold →</Label>
 </div>
}
function Search({f}){
 let focus=smooth((f-37)/11)-smooth((f-66)/10),z=.99+focus*1.35;
 let n=f<41?mix(37,145,f/41):f<72?mix(146,186,(f-41)/31):mix(189,237,(f-72)/24);
 return <div style={{...fill,background:blue}}>
 <Window v="roll" n={n} z={z} x={440*focus} y={895*focus} r={2*(1-ease(f/9))}/>
 {f<43?<><Label x={120} y={225} f={f} r={-6} size={117}>People.</Label><Label x={700} y={475} f={f-9} r={4} size={121} c={white} bg={blue}>Places.</Label><Label f={f-19} x={1365} y={690} size={120}>Text.</Label></>:null}
 {f>=43&&f<73?<Label f={f-43} x={205} y={755} r={-2} bg={blue} c={white} size={87}>Find the night.</Label>:null}
 </div>
}
function World({f}){
 if(f<12)return <div style={{...fill,background:'#061147'}}><Clip v={49} f={6+f*3} z={1.05+f*.045}/><Head f={f} sz={240} foil>TAKE OFF.</Head></div>
 const u=f-12,a=ease(u/18),t=smooth((u-28)/19)-smooth((u-67)/14);
 const n=u<42?mix(39,131,u/42):mix(132,252,(u-42)/42);
 return <div style={{...fill,background:'radial-gradient(ellipse at 55% 50%,#114fe8,#040923 79%)'}}>
 <Window v="world" n={n} z={1+1.35*(1-a)+t*.45} tilt={(1-a)*22} r={-4*(1-a)}/>
 {u<36?<Label x={55} y={712} size={96} f={u-5} r={-5}>Spin Earth.</Label>:null}
 {u>=36&&u<69?<Label x={1228} y={138} size={84} bg={blue} c={white} f={u-36} r={4}>Pinch in.</Label>:null}
 </div>
}
function Video({f}){
 const a=smooth((f-22)/19);
 if(f<48)return <div style={{...fill,background:metal}}>
  <Window v="video" n={mix(60,143,f/48)} z={1.03+.94*a}/>
  {f<29?<Label f={f} x={105} y={86} r={-4} size={91}>Autoplay.</Label>:null}
 </div>;
 let j=Math.floor((f-48)/12);
 return <>
  <Clip v={[24,10,5,38][j]} f={Math.min(59,[5,3,17,18][j]+(f%12)*2)} z={1.1-.095*ease(f%12/9)}/>
  <div style={{...fill,border:'27px solid #090e1c',boxShadow:'inset 0 0 100px #07102b6b'}}/>
  <div style={{position:'absolute',top:61,right:73,padding:'7px 17px',border:'3px solid white',color:white,borderRadius:9,fontWeight:720,fontSize:28}}>HD</div>
  <Mono style={{position:'absolute',left:68,top:70,color:white}}>▶ PLAY</Mono><Mono style={{position:'absolute',left:68,bottom:66,color:white}}>00:0{j+1}:{String(f%12*2).padStart(2,'0')}</Mono>
 </>
}
function Organize({f}){
 let n=f<48?mix(31,81,f/48):mix(83,113,(f-48)/48), zoom=smooth((f-6)/13)-smooth((f-33)/15);
 return <div style={{...fill,background:metal}}>
 <Window v="pin" n={n} z={1+zoom*.36} x={204*zoom} y={93*zoom} />
 {f<49?<><Label f={f} x={70} y={736} size={81} r={-5}>Select.</Label>
 <Label f={f-11} x={667} y={782} size={81} r={2} bg={blue} c={white}>Export.</Label>
 <Label f={f-21} x={1310} y={700} size={81} r={-3}>Favorite.</Label></>:<>
 <Label f={f-49} x={102} y={99} size={100} bg={blue} c={white}>Pin it.</Label><Star x={1530} y={689} size={230} f={f-61}/></>}
 </div>
}
function Best({f}){
 const t=pop(f-1);
 if(f<24){
  return <div style={{...fill,background:blue}}>
  {range(4).map(j=><Print key={j} n={[225,226,230,217][j]} w={528} h={622} x={(j-1.5)*420} y={-35+950*(1-pop(f-2*j))} r={(j-1.5)*8} index={j}/>)}
  <Label f={f-5} size={112} x={460} y={760} r={-3}>Too many takes?</Label></div>;
 }
 const u=f-24;
 return <div style={{...fill,background:metal}}>
  <Window v="pick" n={mix(38,153,u/72)} z={.98+.15*ease(u/34)} />
  <Label f={u} size={88} x={100} y={100} bg={blue} c={white}>Clean up.</Label>
  {u>22?<Label f={u-23} size={83} x={1193} y={816} r={4}>Keep best.</Label>:null}
 </div>
}
function Cities({f}){
 const i=Math.floor(f/24),q=f%24;
 const shot=[126,153,176,200][i]+q*.46;
 return <div style={{...fill,background:i%2?blue:metal}}>
 <Window v="pin" n={shot} z={1.03+(1-ease(q/10))*.38+q*.002} r={(-1)**i*3*(1-ease(q/10))} tilt={(-1)**i*24*(1-ease(q/11))}/>
 <Mono style={{position:'absolute',bottom:93,left:83,color:i%2?white:blue,writingMode:'vertical-lr',transform:'rotate(180deg)'}}>BOARD &nbsp; 0{i+1} / 04</Mono>
 <Star x={i%2?1506:119} y={i%2?140:170} size={185} f={q-2} color={i%2?red:blue}/>
 </div>
}
function Finish({f}){
 const k=Math.floor(f/18),n=[197,215,231,249,267,270][k],a=1-ease((f%18)/9);
 return <div style={{...fill,background:['#a3bbff','#0a0c1a','#7748ca','#002be8','#970020','#970020'][k]}}>
 <Window v="pick" n={n} z={1.02+.06*a} r={a*(k%2?-2:2)} />
 <Label f={f} x={83} y={80} size={89} r={-3}>Five finishes.</Label>
 <div style={{position:'absolute',left:1624,top:764,display:'flex',flexDirection:'column',gap:8}}>{range(5).map(j=><div key={j} style={{height:33,width:Math.min(k,4)===j?140:68,background:['#f5f8ff','#0e0e16','#9a49f6','#003cff','#ff0734'][j],borderRadius:60,border:'2px solid #fffa'}}/>)}</div>
 </div>
}
function End({f}){
 if(f<36){
  const j=Math.floor(f/6);
  return <>
  {j%2?<Photo n={[0,226,0,173,0,230][j]} z={1+f%6*.022}/>:<Clip v={[10,0,24,0,45,0][j]} f={14+f%6*3}/>}
  <div style={{...fill,background:'#02061c33'}}/>
  <div style={{...center}}><Logo f={18} s={.43} dark/></div>
  </>;
 }
 let q=f-36;
 return <div style={{...center,background:metal}}>
 {range(10).map(i=>{let t=ease(q/14),a=2*PI*i/10;return <Print key={i} n={photos[i]} x={(1270*t)*Math.cos(a)} y={900*t*Math.sin(a)} s={1-(t*.09)} r={i*42+t*60} w={500} h={550} index={i}/>})}
 <Logo f={q-5} s={.98}/>
 <Mono style={{position:'absolute',color:blue,fontSize:31,top:729,opacity:clamp((q-14)/8),transform:tr(0,18*(1-ease((q-14)/8)))}}>PHOTO + VIDEO &nbsp; / &nbsp; FOR MAC</Mono>
 </div>
}
const scenes=[Intro,Sources,Magnet,Browse,Search,World,Video,Organize,Best,Cities,Finish,End];
function Film(){
 const frameNum=useCurrentFrame(),{fps}=useVideoConfig(),bar=fps*60/150*8;
 const i=Math.floor(frameNum/bar),f=frameNum%bar;
 const Scene=scenes[i];
 const cut=[0,1,3,4,6,8,9,10].includes(i);
 const slide=i===1||i===3||i===7||i===9;
 const flare=f<4&&i!==11&&(i===2||i===4||i===7||i===10);
 return <AbsoluteFill style={{background:black,overflow:'hidden',fontFamily:'Display',fontWeight:600}}>
 <style>{'@font-face{font-family:Display;font-weight:100 900;src:url('+S('fonts/grain.woff2')+')} @font-face{font-family:Code;src:url('+S('fonts/mono.woff2')+')} *{box-sizing:border-box}'}</style>
 <Audio src={S('Contact.wav')}/>
 <Scene f={f}/>
 {flare?<div style={{...fill,background:ice,opacity:.38*(1-ease(f/5))}}/>:null}
 {cut && f>=91?range(3).map(j=><div key={j} style={{position:'absolute',width:2700,height:365,top:j*360-2,left:0,background:j===1?'#124aff':'#0a27e7',transform:'translateX('+(-2950+ease((f-90-j*.55)/6)*3050)+'px) skewX(-18deg)'}}/>):null}
 {(i>0&&[0,1,3,4,6,8,9,10].includes(i-1)&&f<5)?range(3).map(j=><div key={j} style={{position:'absolute',width:2700,height:365,top:j*360-2,left:-210,background:j===1?'#124aff':'#0a27e7',transform:'translateX('+(ease((f+1-j*.45)/5)*2600)+'px) skewX(-18deg)'}}/>):null}
 </AbsoluteFill>
}
registerRoot(()=> <Composition id="Grain" component={Film} durationInFrames={1152} fps={30} width={1920} height={1080}/>);
