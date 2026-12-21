const {chromium}=require('playwright')
const {PNG}=require('pngjs')
const fs=require('node:fs')
const path=require('node:path')
const assert=require('node:assert/strict')
const http=require('node:http')
const set=process.argv[2]||'path',preview=process.argv.includes('--preview')
const server=http.createServer((req,res)=>{
 const file=new URL(req.url,'http://localhost').pathname.slice(1)
 if(!/^(?:(?:fonts|photos)\/)?[\w.-]+\.(html|js|css|jpg|woff2|svg)$/.test(file)){
  res.writeHead(404).end();return
 }
 fs.readFile(path.join(__dirname,file),(err,buf)=>{
   if(err){res.writeHead(404).end();return}
   const type={html:'text/html',js:'text/javascript',css:'text/css',jpg:'image/jpeg',svg:'image/svg+xml',woff2:'font/woff2'}
   res.setHeader('Content-Type',type[file.split('.').pop()])
   res.end(buf)
 })
})
const rgb=Array.from({length:256},(_,k)=>k<11?k/3294.6:((k/255+.055)/1.055)**2.4)
const Y=(a,i=0)=>.2126*rgb[a[i]]+.7152*rgb[a[i+1]]+.0722*rgb[a[i+2]]
const read=(im,x,y)=>Y(im.data,(im.width*y+x)*4)
async function audit(p){
 const phones=await p.locator('article').evaluateAll(ps=>ps.map(p=>{
   const all=s=>Array.from(p.querySelectorAll(s))
   const counts=['.filled','.quiet','.chip','input[switch]'].map(s=>all(s).length)
   const errors=[]
   for(const b of all('button,input,[role=slider]')){
     if(b.offsetHeight<44||b.offsetWidth<44||b.scrollWidth>b.offsetWidth+1)errors.push('target '+(b.dataset.do||b.tagName))
     if(b.matches('.filled')&&getComputedStyle(b).backgroundColor!=='rgb(20, 43, 72)')errors.push('primary')
     if(b.matches('.quiet,.chip')&&getComputedStyle(b).backgroundColor!=='rgba(0, 0, 0, 0)')errors.push('text control')
   }
   if(counts[0]>1)errors.push('primary count')
   const rect=p.getBoundingClientRect()
   if(rect.top!==16||rect.width!==393||rect.height!==852)errors.push('phone bounds')
   const content=p.querySelector('section,.feed'),bar=p.querySelector('footer,nav')
   if(bar&&content&&bar.getBoundingClientRect().top-content.getBoundingClientRect().bottom<16)errors.push('inset')
   if(bar?.matches('nav')&&getComputedStyle(p,'::after').content!=='none')errors.push('duplicate home indicator')
   if(content&&!content.matches('.feed,.scroll')&&content.scrollHeight>content.clientHeight+1)errors.push('overflow '+(content.scrollHeight-content.clientHeight))
   const boxes=[],walk=document.createTreeWalker(p,NodeFilter.SHOW_TEXT)
   for(let t=walk.nextNode();t;t=walk.nextNode()){
     const e=t.parentElement
     if(!t.textContent.trim()||e.closest('svg,script'))continue
     const r=document.createRange();r.selectNodeContents(t)
     const c=getComputedStyle(e).color.match(/\d+/g).map(Number)
     for(const {x,y,width,height} of r.getClientRects()){
      if(content?.contains(e)&&y>=content.getBoundingClientRect().bottom)continue
      if(width&&height)boxes.push({x,y,width,height,c,text:t.textContent.trim()})
     }
   }
   return {id:p.classList[0],counts,errors,boxes,x:rect.left,y:rect.top,start:+p.querySelector('.hero').dataset.start}
 }))
 const hide=await p.addStyleTag({content:'article *{-webkit-text-fill-color:transparent!important}'})
 const bg=PNG.sync.read(await p.screenshot())
 await hide.evaluate(e=>e.textContent='article>:not(.hero),.hero .copy,article:after{visibility:hidden!important}')
 const base=PNG.sync.read(await p.screenshot())
 await hide.evaluate(e=>e.remove())
 for(const ph of phones){
   let max=0,where=0,contrast=21
   // The sharp photograph has real detail. Check the entire transition and
   // glass, starting at the last row of the sharp subtitle through the safe area.
   const column=Array.from({length:852},(_,i)=>read(base,ph.x+196,ph.y+i))
   for(let i=ph.start;i<848;i++){
     const delta=Math.abs(column[i+4]-column[i])
     if(delta>max){max=delta;where=i}
   }
   // All background pixels, except the antialiased outside corners. Check
   // relative luminance against #fffdf5 and HSV saturation independently.
   if(ph.id!=='sky'){
     const paper=Y([255,253,245])
     let deviation=0,saturation=0
     for(let y=Math.floor(852*.6);y<852;y++)for(let x=0;x<393;x++){
       const dx=Math.max(43.5-x,x-348.5,0),dy=Math.max(0,y-807.5)
       if(dy&&dx*dx+dy*dy>43*43)continue
       const k=((ph.y+y)*base.width+ph.x+x)*4
       const [r,g,b]=base.data.subarray(k,k+3)
       deviation=Math.max(deviation,Math.abs(Y(base.data,k)-paper)/paper)
       saturation=Math.max(saturation,1-Math.min(r,g,b)/Math.max(1,r,g,b))
     }
     console.log(ph.id,'paper ΔY',deviation.toFixed(4),'saturation',saturation.toFixed(4))
     if(!preview){assert(deviation<=.04);assert(saturation<.06)}
   }
   for(const {x,y,width,height,c,text} of ph.boxes){
     let worst=21
     const fg=Y(c)
     for(let i=Math.ceil(x);i<x+width;i++)for(let j=Math.ceil(y);j<y+height;j++){
       const v=read(bg,i,j)
       worst=Math.min(worst,(Math.max(v,fg)+.05)/(Math.min(v,fg)+.05))
     }
     if(worst<4.5)ph.errors.push(text.slice(0,26)+' '+worst.toFixed(2))
     contrast=Math.min(contrast,worst)
   }
   console.log(ph.id,ph.counts.join('/'),'max ΔY',max.toFixed(4),'at',where,'min CR',contrast.toFixed(2),ph.errors)
   if(!preview){assert(max<=.03,ph.id+' glass');assert(contrast>=4.5);assert.deepEqual(ph.errors,[])}
 }
}
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
   const p=await browser.newPage({viewport:{width:2470,height:884}})
   p.on('pageerror',e=>{throw e})
   p.setDefaultTimeout(6000)
   await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
   const url='http://127.0.0.1:'+server.address().port+'/a7.html'
   await p.goto(url+'?sheet&set='+set)
   await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode()),...Array.from(document.querySelectorAll('article'),a=>a.ready)]))
   const width=await p.locator('main').evaluate(m=>m.offsetWidth)
   await p.setViewportSize({width,height:884})
   await audit(p)
   const shot=await p.locator('main').screenshot()
   const temp='/private/tmp/a7-'+set+'.png'
   if(preview)fs.writeFileSync(temp,shot)
   else{
    const checked=PNG.sync.read(fs.readFileSync(temp)),final=PNG.sync.read(shot)
    let sum=0
    for(let k=0;k<final.data.length;k++)sum+=Math.abs(final.data[k]-checked.data[k])
    console.log('Mean channel drift from inspected PNG',sum/final.data.length)
    assert(sum/final.data.length<.05,'Recheck changed pixels in preview first')
    fs.writeFileSync(path.join(__dirname,'../../.concepts/gems/A7-'+set+'.png'),shot)
   }
 }finally{server.close();await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
