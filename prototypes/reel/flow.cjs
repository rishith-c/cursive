// Local comparison boards only. No frame is bundled into the app.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require('playwright');
const out=path.resolve('.concepts/v6');
async function compare({reference,screen}){
  async function decode(src){
    const img=new Image();img.src=src;await img.decode();return img;
  }
  const frame=await decode(reference),phone=await decode(screen);
  const board=document.createElement('canvas');
  board.width=1874;board.height=1704;
  const ctx=board.getContext('2d');
  ctx.scale(2,2);ctx.fillStyle='#eae8e8';ctx.fillRect(0,0,937,852);
  ctx.drawImage(frame,0,274,540,304);
  ctx.drawImage(phone,544,0,393,852);
  return board.toDataURL().split(',')[1];
}
async function render(){
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:3,reducedMotion:'reduce'});
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.route('**/*',route=>{
      const file=path.join(__dirname,path.basename(new URL(route.request().url()).pathname));
      return fs.existsSync(file)?route.fulfill({path:file}):route.abort();
    });
    await page.goto('http://localhost/flow.html#live');
    await page.evaluate(()=>window.ready);
    const click=name=>page.getByRole('button',{name,exact:true}).click({timeout:2200});
    for(const [view,n] of [['live',860],['ask',300]]){
      if(view==='ask'){
        await page.evaluate(()=>location.hash='ask');
        await page.locator('#ask').waitFor({state:'visible'});
      }
      const boxes=await page.evaluate(()=>[...document.querySelectorAll('section:not([hidden]) :is(dd,dt,button,a,#word,#stop,#turn)')].map(el=>{
        const {x,y,right,bottom}=el.getBoundingClientRect();
        return [el.id||el.innerText,Math.round(x),Math.round(y),Math.round(right),Math.round(bottom)];
      }));
      console.table(boxes);
      const png=await page.screenshot();
      const frame=fs.readFileSync('.concepts/reel/frames/'+String(n).padStart(5,'0')+'.jpg');
      const pair=await page.evaluate(compare,{reference:'data:image/jpeg;base64,'+frame.toString('base64'),screen:'data:image/png;base64,'+png.toString('base64')});
      fs.writeFileSync(path.join(out,view+'.png'),png);
      fs.writeFileSync(path.join(out,view+'-pair.png'),Buffer.from(pair,'base64'));
      for(const [id,left,top,right,bottom] of boxes){
        if(left<12||right>381||bottom>830||top<48)errors.push('Out of bounds '+id);
      }
      if(view==='live'){
        const [a,b]=['miles','pace'].map(id=>boxes.find(row=>row[0]===id));
        if(a[1]!==20||a[3]>186||b[1]<207||b[3]>374)errors.push('Metric alignment');
        const ink=await page.evaluate(async src=>{
          const img=new Image();img.src=src;await img.decode();
          const ctx=document.createElement('canvas').getContext('2d');
          ctx.canvas.width=1179;ctx.canvas.height=2556;ctx.drawImage(img,0,0);
          return [[0,15],[18,170],[193,12],[207,168],[378,15]].map(([x,w])=>{
            const d=ctx.getImageData(x*3,109*3,w*3,73*3).data;
            let n=0;for(let i=0;i<d.length;i+=4)if(d[i]<80)n++;return n;
          });
        },'data:image/png;base64,'+png.toString('base64'));
        console.log('Ink pixel counts across the two columns',ink);
        if(ink[0]||ink[2]||ink[4]||ink[1]<10000||ink[3]<10000)errors.push('Clipped metrics');
        await click('Pause');await click('Resume');
      }else{
        for(const mode of ['Ride','Hike','Run']){
          await click(mode);
          assert.equal(await page.locator('#word').textContent(),mode);
          const rect=await page.locator('#stop').boundingBox();
          assert(rect.x+rect.width<381);
        }
        const light=()=>page.evaluate(()=>document.querySelector('#stop').toDataURL());
        const start=await light();
        await page.emulateMedia({reducedMotion:'no-preference'});
        await page.waitForFunction(before=>document.querySelector('#stop').toDataURL()!==before,start,{timeout:5000});
        await page.emulateMedia({reducedMotion:'reduce'});
        await page.getByRole('link',{name:'Find route'}).click();
        await page.evaluate(()=>window.ready);
        await page.getByRole('button',{name:'Start run'}).waitFor({timeout:2500});
      }
    }
    assert.deepEqual(errors,[]);
    console.log('Both views passed bounds, interaction and motion checks');
  }finally{await browser.close()}
}
render().catch(e=>{console.error(e);process.exitCode=1});
