const {chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({args:['--no-sandbox']});
 try {
 await Promise.all([[1440,920],[390,844],[768,1024],[980,730],[1280,720],[320,568]].map(async([width,height])=>{
  const page=await browser.newPage({viewport:{width,height}});
  page.on('pageerror',e=>console.error(e));await page.goto('file://'+process.cwd()+'/release/web/index.html');
  await page.evaluate(()=>document.fonts.ready);
  await page.waitForTimeout(1100);
  for(const t of ([1440,390].includes(width)?[0,.14,.25,.36,.48,.61,.73,.85,1]:[0,1])){
   await page.evaluate(t=>{window.scrollTo(0,limit*t);p=t;target=t;pose(t,0,0)},t);
   await page.waitForTimeout(125);
   await page.screenshot({path:'capture/fly'+width+'-'+Math.round(t*100)+'.jpg',quality:92});
  }
  await page.close();
 }));
 }finally{await browser.close()}
})()
