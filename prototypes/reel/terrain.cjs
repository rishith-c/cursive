// Run from the repo root. Force completion with one readback per measured frame.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require('playwright');
async function check(id){
  assert(['hike','trail'].includes(id));
  const root=path.resolve('prototypes'),out=path.resolve('.concepts/modes');
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:3,reducedMotion:'reduce'});
    const errors=[];
    page.on('pageerror',e=>{errors.push(e.message);console.log(e.message)});
    await page.route('**/*',r=>{
      const f=path.resolve(root,'.'+new URL(r.request().url()).pathname);
      return f.startsWith(root+'/')&&fs.existsSync(f)?r.fulfill({path:f}):r.abort();
    });
    await page.goto('http://localhost/reel/modes.html?mode='+id+'#live');
    await page.evaluate(()=>window.ready);
    const pause=page.getByRole('button',{name:'Pause'});
    assert.equal(await pause.isVisible(),false);
    const shot=async(name,clip)=>{
      const png=await page.screenshot({clip});
      fs.writeFileSync(path.join(out,id+'-'+name+'.png'),png);
    };
    await shot('world');
    await shot('ground',{x:41,y:658,width:284,height:174});
    await shot('depth',{x:11,y:53,width:362,height:171});
    if(!process.argv.includes('--quick')){
      await page.mouse.click(190,357);
      await pause.click({timeout:5000});
      await page.getByRole('button',{name:'Resume'}).click({timeout:5000});
      const stats=await page.evaluate(async id=>{
        const {makeWorld}=await import('/modes/'+id+'/world.js');
        const {render,gl}=makeWorld(),probe=new Uint8Array(4);
        const dbg=gl.getExtension('WEBGL_debug_renderer_info');
        const renderer=gl.getParameter(dbg?dbg.UNMASKED_RENDERER_WEBGL:gl.RENDERER);
        const measure=scale=>{
          const values=[];
          for(let i=-3;i<12;i++){
            const a=performance.now();
            render((i+3)/60,undefined,scale);
            gl.readPixels(100,100,1,1,gl.RGBA,gl.UNSIGNED_BYTE,probe);
            if(i>=0)values.push(performance.now()-a);
          }
          values.sort((a,b)=>a-b);
          return {width:gl.drawingBufferWidth,height:gl.drawingBufferHeight,medianMs:(values[5]+values[6])/2,p90Ms:values[10]};
        };
        return {renderer,full:measure(1),reduced:measure(.75),still:measure(3),error:gl.getError()};
      },id);
      console.log(stats);assert.equal(stats.error,0);
    }
    assert.deepEqual(errors,[]);
  }finally{await browser.close()}
}
check(process.argv[2]).catch(e=>{console.error(e);process.exitCode=1});
