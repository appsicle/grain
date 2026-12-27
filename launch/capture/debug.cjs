const {chromium}=require('playwright');
(async()=>{
const browser=await chromium.launch({args:['--no-sandbox']});const page=await browser.newPage({viewport:{width:1440,height:960}});
await page.goto('file://'+process.cwd()+'/release/web/index.html');
const check=()=>page.evaluate(()=>JSON.stringify({top:document.querySelector('#top').scrollLeft,topY:document.querySelector('#top').scrollTop,
w:document.body.scrollWidth,left:scrollX,scrollY,limit,p,
head:document.querySelector('header').getBoundingClientRect().left,
screenLeft:document.querySelector('.screen').getBoundingClientRect().left,scrolls:[...document.querySelectorAll('*')].filter(n=>n.scrollLeft>0).map(n=>[n.tagName,n.id,n.scrollLeft])})).then(console.log)
await page.waitForTimeout(1000);await check();await page.locator('#enter').click();await page.waitForTimeout(2100);await check();await page.locator('.modes button').nth(2).click();await check();
await browser.close();
})();
