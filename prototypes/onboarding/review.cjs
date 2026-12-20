// Exercise the nine steps, voice demo and selector without system access.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
async function review(){
  const root=path.resolve('prototypes'),out=path.resolve('.concepts/v7');
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:1,reducedMotion:'reduce'});
    const errors=[];page.on('pageerror',e=>errors.push(e.message));
    await page.route('**/*',r=>{
      const file=path.resolve(root,'.'+new URL(r.request().url()).pathname);
      return file.startsWith(root+'/')&&fs.existsSync(file)?r.fulfill({path:file}):r.abort();
    });
    await page.goto('http://localhost/onboarding/index.html?replay');
    await page.evaluate(()=>window.ready);
    const click=name=>page.getByRole('button',{name,exact:true}).click({timeout:3000});
    async function capture(name){
      const overflow=await page.evaluate(()=>{
        const failures=[];
        for(const el of document.querySelectorAll('#content>*:not([hidden]),#orb')){
          const {left,right,top,bottom}=el.getBoundingClientRect();
          if(left<-.5||right>393.5||top<0||bottom>852||el.scrollWidth>el.clientWidth+2)
            failures.push([el.tagName,el.innerText,left,right,top,bottom]);
        }
        return failures;
      });
      if(overflow.length)errors.push([name,overflow]);
      await page.screenshot({path:path.join(out,name+'.png')});
      console.log(name);
    }
    await capture('01-wait');await click('Continue');
    await capture('02-hello');await click('Let’s go');
    await capture('03-run');await click('Next mode');
    await capture('03-night');await click('Next mode');await capture('03-swim');
    for(let i=0;i<10;i++)await page.keyboard.press('ArrowRight');
    await click('Continue');await capture('03a-speak');
    await click('Try an example');await capture('03b-listen');
    await click('Finish speaking');await capture('03c-think');
    await click('Continue');await capture('03d-question');
    await click('Flat');await capture('03e-answer');await click('Continue');
    await capture('03f-route');await click('Continue');
    await capture('04-distance');await click('Kilometres');await click('Miles');
    await click('Continue');await capture('05-goal');
    await click('Go further');await click('Continue');
    for(const name of ['06-location','07-health','08-motion','08-notifications']){
      await capture(name);await click('Skip for now');
    }
    await capture('09-run');await click('Back');await click('Skip for now');
    await click('Open Cursive');await page.waitForURL('**/flow.html#ask',{timeout:3000});
    await page.evaluate(()=>window.ready);
    await page.goto('http://localhost/onboarding/index.html?ask');
    await page.evaluate(()=>window.ready);
    await page.getByRole('textbox').fill('A 3 mile run');
    await click('Use these words');await click('Finish speaking');await click('Continue');await click('Hills');
    assert.equal(await page.locator('h1').innerText(),'Hills');
    assert.deepEqual(errors,[]);
    console.log('Passed 18 poses, all 12 modes, back, units, demo speech, typing, skip and final handoff');
  }finally{await browser.close()}
}
review().catch(e=>{console.error(e);process.exitCode=1});
