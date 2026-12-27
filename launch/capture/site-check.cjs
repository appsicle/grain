const {chromium}=require('playwright');
const assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({args:['--no-sandbox']});
 try{
 for (let [width,height] of [[1440,960],[390,845],[768,1024],[980,840],[320,680]]){
  const p=await browser.newPage({viewport:{width,height}});
  const errs=[];
  p.on('pageerror',e=>errs.push(e.message));p.on('requestfailed',req=>{if(!req.failure().errorText.includes('ERR_ABORTED'))errs.push(req.url())});
  await p.goto('file://'+process.cwd()+'/release/web/index.html');
  await p.evaluate(()=>document.fonts.ready);await p.waitForTimeout(950);
  console.log(width,await p.evaluate(()=>[document.body.scrollWidth,document.querySelector('.intro').getBoundingClientRect().right,document.querySelector('.board').getBoundingClientRect().x,document.querySelector('h1').getBoundingClientRect().height]));
  await p.screenshot({path:'capture/home'+width+'.jpg',quality:87});
  if(width===1440 || width===390){
   const cursor=await p.locator('.friends').boundingBox();
   let x=cursor.x+cursor.width*.5,y=cursor.y+cursor.height*.5;
   await p.mouse.move(x,y);await p.mouse.down();await p.mouse.move(x+40,y+20,{steps:8});await p.mouse.up();
   assert(await p.locator('.reset').isVisible());assert(!(await p.locator('dialog#viewer').isVisible()));
   await p.locator('.reset').click();await p.waitForTimeout(300);await p.locator('.friends').click();
   assert(await p.locator('#viewer').isVisible());
   const first=await p.locator('output').textContent();await p.keyboard.press('ArrowRight');
   assert((await p.locator('output').textContent())!==first);await p.keyboard.press('Escape');
   await p.locator('.intro .watch').click();
   await p.waitForFunction(()=>document.querySelector('#cinema video').currentTime>.12,null,{timeout:5500});
   await p.keyboard.press('Escape');
   await p.locator('#enter').click();
   await p.waitForFunction(()=>!document.getElementById('inside').inert,null,{timeout:3800});
   await p.waitForTimeout(510);
   for(const btn of await p.locator('.modes button').all()){
    await btn.click();
    await p.waitForFunction(()=>document.querySelector('.screen video').currentTime>0,null,{timeout:7000});
   }
   await p.locator('.pause').click();
   const box=await p.locator('.screen').boundingBox();
   console.log('screen center',width,box.x+box.width/2);
   assert(Math.abs(box.x+box.width/2-width/2)<4);
   await p.screenshot({path:'capture/inside'+width+'.jpg',quality:87});
   await p.locator('#enter').click();
   await p.waitForFunction(()=>window.scrollY===0,null,{timeout:4000});
   await p.emulateMedia({reducedMotion:'reduce'});
   await p.locator('#enter').click();await p.waitForTimeout(200);
   assert(await p.evaluate(()=>document.querySelector('.screen video').paused && !document.querySelector('#inside').inert));
   assert(!(await p.locator('#sources, #get').count()));
  }
  console.log('errors',errs);assert.deepEqual(errs,[]);
  await p.close();
 }
 } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
