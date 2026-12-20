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
    const liveOnly=process.argv.includes('--live');
    const click=name=>page.getByRole('button',{name,exact:true}).click({timeout:2200});
    const reports=process.argv.includes('--reports');
    const views=reports?[['route',55],['summary',947]]:[['live',860],['ask',300]];
    for(const [view,n] of views){
      if(reports){
        await page.evaluate(name=>location.hash=name,view);
        await page.locator(view==='route'?'#plan':'#recap').waitFor({state:'visible'});
      }
      if(liveOnly&&view!=='live')continue;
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
      if(!process.env.TEST_ONLY){
        fs.writeFileSync(path.join(out,view+'.png'),png);
        fs.writeFileSync(path.join(out,view+'-pair.png'),Buffer.from(pair,'base64'));
      }
      for(const [id,left,top,right,bottom] of boxes){
        if(left<12||right>381||bottom>830||top<48)errors.push('Out of bounds '+id);
      }
      if(reports){
        const checks=await page.evaluate(()=>{
          const root=document.querySelector('.report:not([hidden])');
          const rect=node=>node.getBoundingClientRect();
          const issues=[];
          const check=condition=>{if(!condition)issues.push('Spacing in '+root.id)};
          const baselines=[];
          for(const list of root.querySelectorAll('dl')){
            const row=[];
            let right=0;
            for(const group of list.children){
              const dd=group.querySelector('dd'),dt=group.querySelector('dt');
              const mark=document.createElement('span');
              mark.style.cssText='display:inline-block;width:0;height:0;vertical-align:baseline';
              dd.append(mark);row.push(rect(mark).top);mark.remove();
              check(rect(group).left-right>7&&rect(group).right<382);
              check(rect(dt).height<22&&rect(dt).top-rect(dd).bottom>=4);
              right=rect(group).right;
            }
            check(new Set(row).size===1);baselines.push(row);
          }
          let bottom=0;
          for(const child of root.children){
            const box=rect(child);
            if(box.left<0||box.right>393.1||box.top<bottom||box.bottom>824)
              issues.push([child.id||child.className,box.toJSON(),bottom]);
            bottom=box.bottom;
          }
          for(const el of root.querySelectorAll('dt,dd,button,#courseInfo>div,#reading')){
            if(rect(el).height>Math.ceil(parseFloat(getComputedStyle(el).lineHeight))+1&&el.tagName!=='BUTTON')
              issues.push('Wrapped '+el.innerText);
          }
          return {issues,baselines};
        });
        console.log(view,checks);errors.push(...checks.issues);
        if(view==='route'){
          await click('Other routes');
          assert.match(await page.locator('#courseInfo').innerText(),/Lake Circuit/);
          await click('Details');
          await page.getByRole('link',{name:'Start run'}).click();
          await page.getByRole('button',{name:'Pause'}).waitFor({timeout:2500});
        }else{
          await click('Heart rate zones');
          assert.match(await page.locator('#breakdown').innerText(),/16:28/);
          await click('Splits');
          await page.locator('#trace').press('ArrowRight');
          assert.equal(await page.locator('#trace').getAttribute('aria-valuenow'),'72');
          await page.getByRole('link',{name:'Done'}).click();
          await page.getByRole('link',{name:'Find route'}).waitFor({timeout:2500});
        }
      }else if(view==='live'){
        const [a,b]=['miles','pace'].map(id=>boxes.find(row=>row[0]===id));
        if(a[1]!==20||b[1]-a[3]<50||b[3]>374)errors.push('Metric alignment');
        const baselines=await page.evaluate(()=>{
          for(const dt of document.querySelectorAll('#live dt')){
            if(dt.clientHeight>Math.ceil(parseFloat(getComputedStyle(dt).lineHeight))||dt.scrollWidth>dt.parentElement.clientWidth)
              throw Error('Label overflows '+dt.innerText);
          }
          return Array.from(document.querySelectorAll('#top dd'),dd=>{
            const mark=document.createElement('span');
            mark.style.cssText='display:inline-block;width:0;height:0;vertical-align:baseline';
            dd.append(mark);
            const y=mark.getBoundingClientRect().top;
            mark.remove();
            return y;
          });
        });
        assert.equal(baselines[0],baselines[1]);
        console.log('Shared baseline',baselines);
        const ink=await page.evaluate(async src=>{
          const img=new Image();img.src=src;await img.decode();
          const ctx=document.createElement('canvas').getContext('2d');
          ctx.canvas.width=1179;ctx.canvas.height=2556;ctx.drawImage(img,0,0);
          if(ctx.getImageData(12,810,1,1).data.join(',')!=='247,243,244,255')throw Error('Paper pixel mismatch');
          return [[0,15],[18,160],[179,37],[217,158],[378,15]].map(([x,w])=>{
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
        await page.getByRole('link',{name:'Start run'}).waitFor({timeout:2500});
      }
    }
    if(liveOnly||reports){assert.deepEqual(errors,[]);return}
    await page.emulateMedia({reducedMotion:'no-preference'});
    await page.goto('http://localhost/flow.html?manual#take');
    await page.evaluate(()=>window.ready);
    const previews=[];
    for(const index of [26,110,180,287,385,484,502,553,779]){
      const state=await page.evaluate(n=>{
        window.seekTake(n);
        const c=document.querySelector('#hills').getContext('2d');
        const pixels=c.getImageData(0,545*3,1179,22*3).data;
        for(let i=3;i<pixels.length;i+=4)if(pixels[i])throw Error('Terrain crosses into the metrics');
        const dot=c.getImageData(558,1458,1,1).data;
        if(dot[0]!==244||dot[1]!==68)throw Error('Contact moved');
        return ['#miles','#pace','#word','#rideWord','#stop'].map(id=>{
          const rect=document.querySelector(id).getBoundingClientRect();
          return [Math.round(rect.left),Math.round(rect.right)];
        });
      },index);
      console.log('Timeline',index,state);
      if(process.argv.includes('--preview'))previews.push((await page.screenshot({type:'jpeg',quality:80,scale:'css'})).toString('base64'));
      if(index>550)assert(state[1][1]<380&&state[1][0]-state[0][1]>=48);
    }
    if(previews.length){
      const sheet=await page.evaluate(async frames=>{
        const el=document.createElement('canvas');
        el.width=789;el.height=1704;
        const ctx=el.getContext('2d');
        for(const [i,data] of frames.entries()){
          const im=new Image();im.src='data:image/jpeg;base64,'+data;await im.decode();
          ctx.drawImage(im,i%3*263,Math.floor(i/3)*568,262,567);
        }
        return el.toDataURL('image/jpeg',.86);
      },previews);
      console.log(sheet);
    }
    assert.deepEqual(errors,[]);
    console.log('Both views passed bounds, interaction and motion checks');
  }finally{await browser.close()}
}
render().catch(e=>{console.error(e);process.exitCode=1});
