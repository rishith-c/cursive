// Run from the project root with Playwright available. No external requests.
const {chromium}=require('playwright');
const fs=require('node:fs'),path=require('node:path');
const out=path.resolve('.concepts/v5');
async function render(){
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'chrome',headless:true});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:3});
    page.on('pageerror',error=>console.error(error));
    await page.route('**/*',route=>{
      const file=path.join(__dirname,path.basename(new URL(route.request().url()).pathname));
      return fs.existsSync(file)?route.fulfill({path:file}):route.abort();
    });
    await page.goto('http://localhost/report.html');
    await page.evaluate(()=>window.ready);
    console.log(await page.evaluate(()=>({total,now:metrics(0,at),sample:rows[at],splits:[0,50,100].map(i=>metrics(i,i+50))})));
    const views=process.argv.slice(2);
    for(const view of views.length?views:['live','route','summary','ask']){
      await page.evaluate(name=>screen(name),view);
      if(view==='live'){
        const aligned=await page.evaluate(()=>{
          const ink=(x,w)=>{
            const pixels=c.getImageData(x*3,94*3,w*3,93*3).data;
            let count=0;for(let i=0;i<pixels.length;i+=4)if(pixels[i]<80)count++;
            return count;
          };
          return ink(22,154)>18000&&ink(208,162)>18000&&!ink(0,15)&&!ink(380,13);
        });
        if(!aligned)throw Error('Live metrics escaped their columns');
      }
      await page.screenshot({path:path.join(out,view+'.png')});
      if(view==='live'){
        await page.getByRole('button',{name:'Pause'}).click();
        await page.getByRole('button',{name:'Resume'}).click();
      }
    }
    await page.evaluate(()=>screen('ask'));
    for(const name of ['Find route','Start run','Pause','Resume','Splits']){
      await page.getByRole('button',{name,exact:true}).click({timeout:2500});
    }
    await page.mouse.move(180,362);await page.mouse.down();await page.mouse.move(318,362);await page.mouse.up();
    await page.getByRole('button',{name:'Done'}).click();
    console.log(await page.evaluate(()=>({zones:zones(),returnedTo:current})));
  }finally{await browser.close()}
}
render().catch(error=>{console.error(error);process.exitCode=1});
