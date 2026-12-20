const {chromium}=require('playwright');
const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
async function test(){
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:2,reducedMotion:'reduce'});
    const errors=[];page.on('pageerror',e=>errors.push(e.message));
    await page.route('**/*',r=>{
      const f=path.join(__dirname,path.basename(new URL(r.request().url()).pathname));
      return fs.existsSync(f)?r.fulfill({path:f}):r.abort();
    });
    await page.goto('http://localhost/light.html');
    await page.evaluate(()=>window.ready);
    const out='.concepts/v7';fs.mkdirSync(out,{recursive:true});
    const sample=()=>page.evaluate(()=>{
      const gl=document.querySelector('canvas').getContext('webgl2');
      const pix=new Uint8Array(4);gl.readPixels(2,2,1,1,gl.RGBA,gl.UNSIGNED_BYTE,pix);return pix[0];
    });
    await page.screenshot({path:out+'/light.png'});
    assert(await sample()<32);
    await page.getByRole('button').click();assert(await sample()>225);
    await page.screenshot({path:out+'/light-paper.png'});
    await page.getByRole('button').click();assert(await sample()<32);
    assert.deepEqual(errors,[]);console.log('Light, paper sweep endpoints and return passed');
  }finally{await browser.close()}
}
test().catch(e=>{console.error(e);process.exitCode=1});
