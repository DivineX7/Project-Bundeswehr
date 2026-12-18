const {chromium}=require(process.argv[2] || 'playwright');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const base=path.dirname(__dirname);
(async()=>{
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--enable-unsafe-swiftshader','--disable-background-networking']});
  try{
    const errors=[];
    const page=await browser.newPage({viewport:{width:1250,height:1030},offline:true});
    page.on('pageerror',e=>{errors.push(e.message);console.log(e.message)});
    page.on('console',e=>{if(e.type()==='error') {errors.push(e.text());console.log(e.text())}});
    await page.goto(pathToFileURL(path.join(base,'Marder-3D.html')).href);
    await page.waitForSelector('#stage[data-ready=true]',{timeout:18000});
    const canvas=page.locator('canvas');
    const still=await canvas.screenshot({path:path.join(base,'Marder.png')});
    await page.click('#side');
    await page.locator('#turret').fill('40');
    await page.locator('#gun').fill('15');
    await page.locator('#milan').fill('10');
    await page.locator('#ramp').fill('84');
    await page.locator('#L').fill('-95');
    await page.locator('#R').fill('70');
    assert.deepEqual(await page.locator('output').allTextContents(),['40°','15°','10°','84°','-95 cm','70 cm']);
    const moved=await canvas.screenshot({path:path.join(__dirname,'Drehprobe.png')});
    assert(!still.equals(moved));
    await page.click('#rear');
    await page.click('#rts');
    await page.click('#reset');
    assert.deepEqual(await page.locator('output').allTextContents(),['0°','0°','0°','0°','0 cm','0 cm']);
    for (const width of [1250,375]){
      await page.setViewportSize({width,height:900});
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    }
    assert.deepEqual(errors,[]);
    console.log('Offline rendering, rotation, reset and width checks passed');
  }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});
