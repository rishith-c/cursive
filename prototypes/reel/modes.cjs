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
      const pause=page.getByRole('button',{name:'Pause'});
      await pause.waitFor({timeout:3000});
      assert.equal((await page.locator('canvas').boundingBox()).width,393);
      if(!process.env.TEST_ONLY)await page.screenshot({path:path.join(out,id+'-live.png')});
      await pause.click();
      await page.getByRole('button',{name:'Resume'}).click({timeout:3000});
      assert.deepEqual(errors,[]);
      console.log(id,'Ask, Live, Pause and Resume passed');
    }
  }finally{await browser.close()}
}
render().catch(e=>{console.error(e);process.exitCode=1});
