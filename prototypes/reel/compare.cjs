// Run with Node and Playwright from the project root. The reference files stay local.
const fs=require('node:fs'),path=require('node:path');
const { chromium }=require('playwright');
const options=process.argv.includes('--options');
const out=path.resolve(options?'.concepts/v4':'.concepts/v3');
const frames=[60,150,300,540,790];
const names=['ask','distance','route','go','live'];
const imageURL=filename=>'data:image/'+path.extname(filename).slice(1).replace('jpg','jpeg')+';base64,'+fs.readFileSync(filename,'base64');
const write=(filename,data)=>fs.writeFileSync(path.join(out,filename+'.png'),Buffer.from(data.split(',')[1],'base64'));
async function review(){
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:3});
    page.on('pageerror',e=>console.error(e.message));
    await page.route('**/*',route=>{
      const base=path.basename(new URL(route.request().url()).pathname);
      const local=path.join(__dirname,base);
      return fs.existsSync(local)?route.fulfill({path:local}):route.abort();
    });
    await page.goto('http://localhost/index.html');
    await page.evaluate(()=>window.ready);
    if(options){
      const studies=await page.evaluate(()=>Object.keys(variants));
      for(const id of studies){
        const data=await page.evaluate(name=>{variant(name);return canvas.toDataURL()},id);
        write(id,data);
        if(id.startsWith('live-')){
          const pause=page.getByRole('button',{name:'Pause',exact:true});
          const {width,height}=await pause.boundingBox();
          if(width<64||height<64)throw Error('Pause target too small');
          await pause.click();
          await page.getByRole('button',{name:'Resume',exact:true}).click();
          console.log(id,width,height,'pause/resume checked');
        }
      }
      return;
    }
    for(const id of [0,2,1,3,4]){
      const reference=imageURL('.concepts/reel/frames/'+String(frames[id]).padStart(5,'0')+'.jpg');
      const cover=(id===0||id===2)?imageURL('.concepts/refs/esg-cover.webp'):null;
      const data=await page.evaluate(async ({reference,id,cover})=>{
        const result={};
        async function decode(url){const im=new Image();im.src=url;await im.decode();return im}
        const frame=await decode(reference);
        const board=document.createElement('canvas'),b=board.getContext('2d');
        function sheet(w,h){board.width=w*2;board.height=h*2;b.scale(2,2);b.fillStyle='#eee';b.fillRect(0,0,w,h)}
        paint(id,true);
        sheet(1082,304);b.drawImage(frame,0,0,540,304);b.drawImage(canvas,542,0,540,304);
        result.match=board.toDataURL();
        sheet(540,304);b.drawImage(frame,0,0,540,304);b.globalAlpha=.5;b.drawImage(canvas,0,0,540,304);
        result.overlay=board.toDataURL();
        paint(id,false);result.phone=canvas.toDataURL();
        sheet(937,852);
        b.fillStyle=id>=3?'#08070a':'#fff';b.fillRect(0,0,540,852);
        b.drawImage(frame,0,274,540,304);
        b.drawImage(canvas,544,0,393,852);
        result.pair=board.toDataURL();
        if(cover){
          const source=await decode(cover);
          sheet(1250,852);
          b.drawImage(source,0,0,source.height,source.height,0,0,852,852);
          b.drawImage(canvas,857,0,393,852);
          result.cover=board.toDataURL();
        }
        return result;
      },{id,reference,cover});
      const name=names[id];
      for(const [kind,image] of Object.entries(data)){
        write(kind==='pair'?'0'+(id+1)+'-'+name:name+'-'+kind,image);
      }
      console.log(name);
    }
  }finally{await browser.close()}
}
review().catch(e=>{console.error(e);process.exitCode=1})
