// Capture the same page with evenly spaced input samples. No screen content.
const {chromium}=require('playwright');
const path=require('node:path');
const folder=path.join(process.cwd(),'capture/parallax');
const {mkdirSync}=require('node:fs');
mkdirSync(folder,{recursive:true});
(async()=>{
 const browser=await chromium.launch({args:['--no-sandbox']});
 try{
 await Promise.all(Array.from({length:5},async(_,j)=>{
   const page=await browser.newPage({viewport:{width:1440,height:920}});
   await page.goto('file://'+process.cwd()+'/release/web/index.html');
   await page.evaluate(async()=>{
     await document.fonts.ready;
     await Promise.all([...document.images].filter(i=>i.src).map(i=>i.decode().catch(()=>{})));
     userPaused=true;demo.src='media/board.mp4';demo.load();
     await new Promise(ok=>demo.onloadeddata=ok);
     opening=1;window.requestAnimationFrame=()=>0;
   });
   for(let f=48*j;f<48*(j+1);f++){
     await page.evaluate(async f=>{
       const between=(a,b)=>.5-.5*Math.cos(Math.PI*clamp((f-a)/(b-a)));
       let t=between(40,116)*(1-between(173,233));
       let x=.75*Math.sin(f*Math.PI/60),y=.52*Math.sin(f*Math.PI/40);
       if(f>108&&f<204) {
         const seek=Math.max(0,(f-109)/30);
         if(Math.abs(demo.currentTime-seek)>.002){
           await new Promise(ok=>{demo.onseeked=ok;demo.currentTime=seek});
         }
       }
       opening=1;p=target=t;pose(t,x,y);
     },f);
     await page.screenshot({path:path.join(folder,String(f).padStart(4,'0')+'.jpg'),type:'jpeg',quality:92,timeout:20000});
   }
   await page.close();
 }));
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
