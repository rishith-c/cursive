// From repository root: node prototypes/reel/modes.cjs night race wander
const {chromium}=require('playwright');
const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
async function render(){
  const root=path.resolve('prototypes'),out=path.resolve('.concepts/modes');
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,channel:'chrome',args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:3,reducedMotion:'reduce'});
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.route('**/*',route=>{
      const file=path.resolve(root,'.'+new URL(route.request().url()).pathname);
      if(!file.startsWith(root+'/')||!fs.existsSync(file))return route.abort();
      return route.fulfill({path:file});
    });
    for(const id of process.argv.slice(2)){
      assert(/^[a-z]+$/.test(id));
      await page.goto('http://localhost/reel/modes.html?mode='+id+'#ask');
      await page.evaluate(()=>window.ready);
      await page.getByRole('button',{name:'Start'}).click({timeout:3000});
      if(['snow','climb','hike','trail'].includes(id)){
        await page.waitForFunction(()=>document.querySelector('canvas').ariaLabel.includes('live'));
        await page.mouse.click(195,412);
      }
      const pause=page.getByRole('button',{name:'Pause'});
      await pause.waitFor({timeout:3000});
      assert.equal((await page.locator('canvas').boundingBox()).width,393);
      if(!process.env.TEST_ONLY)await page.screenshot({path:path.join(out,id+'-live.png')});
      if(id==='wander'){
        await page.mouse.click(185,425);
        if(!process.env.TEST_ONLY)await page.screenshot({path:path.join(out,'wander-home.png')});
        await page.mouse.click(185,425);
      }
      await pause.click();
      await page.getByRole('button',{name:'Resume'}).click({timeout:3000});
      if(id==='night'){
        await page.emulateMedia({reducedMotion:'no-preference'});
        await page.evaluate(()=>location.hash='ask');
        await page.getByRole('button',{name:'Turn orb to change mode'}).click({timeout:3000});
        await page.waitForURL('**/modes.html?mode=race#ask',{timeout:3000});
        await page.waitForFunction(()=>document.querySelector('canvas').ariaLabel.startsWith('Race'));
        await page.evaluate(()=>new Promise(resolve=>{
          const start=performance.now();
          const tick=now=>now-start>700?resolve():requestAnimationFrame(tick);
          requestAnimationFrame(tick);
        }));
        await page.emulateMedia({reducedMotion:'reduce'});
      }
      assert.deepEqual(errors,[]);
      console.log(id,'Ask, Live, Pause and Resume passed');
    }
  }finally{await browser.close()}
}
render().catch(e=>{console.error(e);process.exitCode=1});
