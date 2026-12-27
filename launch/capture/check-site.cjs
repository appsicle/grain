const {chromium,webkit}=require('playwright');
require('node:fs').mkdirSync('release/build', {recursive:true});
const assert=require('node:assert/strict');
(async()=>{
 const wk=process.argv.includes('webkit');
 const browser=wk?await webkit.launch({headless:true}):await chromium.launch({args:['--no-sandbox']});
 try{
 for (let [width,height] of [[1440,960],[390,845]]){
  const p=await browser.newPage({viewport:{width,height}});
  const errs=[];
  p.on('pageerror',e=>{errs.push(e.message);console.log(e.message)});p.on('requestfailed',req=>{if(!/ERR_ABORTED|Load request cancelled/.test(req.failure().errorText))errs.push([req.url(),req.failure().errorText])});
  if(process.env.FIX)await p.route("**/site.js*",r=>r.fulfill({path:process.cwd()+"/release/web/site.js",contentType:"text/javascript"}));
  p.on("console",m=>console.log(m.text().slice(0,135)));
  p.setDefaultTimeout(30000);
  p.on("response",r=>{if(r.status()>=400)console.log('HTTP',r.status(),r.url())});
  await p.goto(process.env.SITE||'file://'+process.cwd()+'/release/build/preview/index.html',{waitUntil:'domcontentloaded',timeout:30000});
  await p.evaluate(()=>document.fonts.ready);await p.waitForTimeout(950);
  console.log(width,await p.evaluate(()=>[document.body.scrollWidth,document.querySelector('.intro').getBoundingClientRect().right,document.querySelector('.board').getBoundingClientRect().x,document.querySelector('h1').getBoundingClientRect().height]));
  await p.screenshot({path:'release/build/live-'+(wk?'s':'c')+'home'+width+'.jpg',quality:87});
  if(width===1440 || width===390){
   await p.evaluate(()=>{const v=document.querySelector('#cinema video');for(const e of ['playing','waiting','pause','stalled','seeking','error','seeked','loadedmetadata'])v.addEventListener(e,()=>console.log('trailer',e,v.currentTime,v.readyState,v.error?.message));});
   const cursor=await p.locator('.friends').boundingBox();
   let x=cursor.x+cursor.width*.5,y=cursor.y+cursor.height*.5;
   await p.mouse.move(x,y);await p.mouse.down();await p.mouse.move(x+40,y+20,{steps:8});await p.mouse.up();
   assert(await p.locator('.reset').isVisible());assert(!(await p.locator('dialog#viewer').isVisible()));
   await p.locator('.reset').click();await p.waitForTimeout(300);await p.locator('.friends').click();
   assert(await p.locator('#viewer').isVisible());
   const first=await p.locator('output').textContent();await p.keyboard.press('ArrowRight');
   assert((await p.locator('output').textContent())!==first);await p.keyboard.press('Escape');
   await p.locator('.intro .watch').click();
   await p.waitForFunction(()=>document.querySelector('#cinema video').currentTime>.65,null,{timeout:28000});
   await p.evaluate(()=>{document.querySelector('#cinema video').currentTime=26});
   await p.waitForFunction(()=>{let v=document.querySelector('#cinema video');return !v.seeking&&v.currentTime>26.1},null,{timeout:28000});
   console.log('Trailer and seek passed');
   await p.locator('#cinema .close').click();
   console.log('closed trailer');await p.locator('#enter').click();
   await p.waitForFunction(()=>!document.getElementById('inside').inert,null,{timeout:12500});
   await p.waitForTimeout(510);
   for(const btn of await p.locator('.modes button').all()){
    console.log(await btn.textContent());await btn.click();await p.waitForTimeout(600);
    await p.waitForFunction(()=>{const t=demo.currentTime*30;return !demo.seeking && demo.readyState>=2 && t>starts[chapter]+2 && t<starts[chapter+1] && demo.style.opacity!=="0"},null,{timeout:12500});
   }
   await p.locator('.pause').click();
   const box=await p.locator('.screen').boundingBox();
   console.log('screen center',width,box.x+box.width/2);
   assert(Math.abs(box.x+box.width/2-width/2)<4);
   await p.screenshot({path:'release/build/live-'+(wk?'s':'c')+'inside'+width+'.jpg',quality:87});
   await p.locator('#enter').click();
   await p.waitForFunction(()=>window.scrollY===0,null,{timeout:9000});
   await p.emulateMedia({reducedMotion:'reduce'});
   await p.locator('#enter').click();await p.waitForTimeout(570);
   assert(await p.evaluate(()=>document.querySelector('.screen video').paused && !document.querySelector('#inside').inert));
   assert(!(await p.locator('#sources, #get').count()));
  }
  assert.deepEqual(errs,[]);console.log('Page and network checks passed');
  await p.close();
 }
 } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
