const {chromium}=require('playwright')
const sharp=require('sharp')
const {PNG}=require('pngjs')
const {join}=require('node:path')
const {pathToFileURL}=require('node:url')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const url=pathToFileURL(join(__dirname,'a7.html')).href
const options=process.argv.includes('--a13')
const set=options?'path13':'path12'
const name=options?'A13-edges.png':'A12-path.png'
const file='/private/tmp/'+name
const preview=process.argv.includes('--preview')
async function ready(p){
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
}
const lin=Array.from({length:256},(_,k)=>k<11?k/3294.6:((k/255+.055)/1.055)**2.4)
const lum=(data,k=0)=>.05+.2126*lin[data[k]]+.7152*lin[data[k+1]]+.0722*lin[data[k+2]]
async function checkEdges(p){
 const crops=await p.locator('[data-edge="2"] article,[data-edge="3"] article').evaluateAll(phones=>phones.map(a=>{
   const img=a.querySelector('.hero img'),r=img.getBoundingClientRect()
   const edge=a.querySelector('.pane').getBoundingClientRect().top-r.top
   return {name:img.src.split('/').pop(),focus:parseFloat(getComputedStyle(img).objectPosition)/100,width:r.width,height:r.height,edge,
     stops:getComputedStyle(a).getPropertyValue('--edge-tones').match(/#[0-9a-f]{6}/gi)}
 }))
 for(const {name,focus,width,height,edge,stops} of crops){
   const photo=sharp(join(__dirname,'photos',name))
   const info=await photo.metadata(),w=Math.round(info.width*height/info.height)
   const left=Math.round((w-width)*focus)
   const data=await photo.resize(w,height,{fit:'fill'}).extract({top:edge-48,left,width,height:48}).removeAlpha().raw().toBuffer()
   const means=stops.map((hex,i)=>{
     const sum=[0,0,0],first=Math.round(width*i/5),last=Math.round(width*(i+1)/5)
     for(let y=0;y<48;y++)for(let x=first;x<last;x++)for(let c=0;c<3;c++)sum[c]+=data[(y*width+x)*3+c]
     return sum.map(v=>Math.round(v/(48*(last-first))))
   })
   console.log(name,means.map(rgb=>'#'+rgb.map(n=>n.toString(16).padStart(2,'0')).join('')).join(','))
   means.forEach((rgb,i)=>rgb.forEach((v,k)=>assert(Math.abs(v-parseInt(stops[i].slice(1+k*2,3+k*2),16))<=4)))
 }
}
async function check(p,shot){
 const report=await p.locator('article').evaluateAll(phones=>phones.map(a=>{
   const sel=s=>a.querySelector(s),all=s=>Array.from(a.querySelectorAll(s))
   const screen=a.classList[0],current=a.parentElement.matches('.option-2')
   const box=a.getBoundingClientRect(),bar=sel('footer,nav'),flow=sel('.feed,section')
   const gap=bar.getBoundingClientRect().top-flow.getBoundingClientRect().bottom
   const counts=['.filled','.quiet','.chip','nav button','input','.symbol'].map(s=>all(s).length)
   const errors=[]
   if(box.width!==393||box.height!==852||counts[0]>1)errors.push('bounds or primary count')
   if(current&&gap<24)errors.push('bar clearance')
   if(!sel('.feed')&&flow.scrollHeight>flow.clientHeight)errors.push('overflow '+(flow.scrollHeight-flow.clientHeight))
   if(sel('nav')&&(getComputedStyle(a,'::after').content!=='none'||getComputedStyle(bar).borderTopWidth!=='0px'))errors.push('navigation backing')
   const rects=[]
   for(const b of all('button,input')){
     const r=b.getBoundingClientRect()
     if(r.width<44||r.height<44||b.scrollWidth>b.clientWidth+1)errors.push('target '+b.dataset.do)
     // Only the portion inside the scrollport can receive a tap.
     if(flow.contains(b)){
       const clip=flow.getBoundingClientRect()
       if(r.top>=clip.bottom||r.bottom<=clip.top)continue
       r.height=Math.min(r.bottom,clip.bottom)-r.top
     }
     for(const q of rects)if(r.x<q.right&&q.x<r.right&&r.y<q.bottom&&q.y<r.bottom)errors.push('overlap '+b.dataset.do)
     rects.push(r)
   }
   if(sel('.stub')&&(!sel('.stub small').textContent.includes('Scan to join')||!sel('.stub img[src="demo-invite.svg"]')))errors.push('ticket')
   const lines=[],walker=document.createTreeWalker(a,NodeFilter.SHOW_TEXT)
   function line(r,fg,text){
     if(r.width&&r.height)lines.push({x:r.x,y:r.y,w:r.width,h:r.height,fg,text})
   }
   for(let t=walker.nextNode();t;t=walker.nextNode()){
     const e=t.parentElement
     if(!t.textContent.trim()||e.closest('svg'))continue
     const range=document.createRange()
     range.selectNodeContents(t)
     for(const r of range.getClientRects()){
       if(flow.contains(e)&&r.y>=flow.getBoundingClientRect().bottom)continue
       line(r,getComputedStyle(e).color.match(/\d+/g).map(Number),t.textContent.trim())
     }
   }
   if(sel('input'))line(sel('input').getBoundingClientRect(),getComputedStyle(sel('input'),'::placeholder').color.match(/\d+/g).map(Number),'Ask field')
   return {screen,current,edge:Number(a.parentElement.dataset.edge),gap,counts,errors,lines,image:sel('.hero img').src}
 }))
 const mask=await p.addStyleTag({content:'article *,input::placeholder{-webkit-text-fill-color:transparent!important}'})
 const bg=PNG.sync.read(await p.locator('main').screenshot())
 await mask.evaluate(e=>e.remove())
 const fg=PNG.sync.read(shot)
 for(const [n,row] of report.entries()){
   let least=21
   for(const l of row.lines){
     let peak=1,min=21
     const ink=lum(l.fg)
     for(let y=Math.ceil(l.y);y<l.y+l.h;y++)for(let x=Math.ceil(l.x);x<l.x+l.w;x++){
       const k=4*(y*bg.width+x),paper=lum(bg.data,k),r=lum(fg.data,k)/paper
       peak=Math.max(peak,r,1/r)
       min=Math.min(min,Math.max(paper/ink,ink/paper))
     }
     least=Math.min(min,least,peak)
     if(Math.min(peak,min)<4.5)console.log(n,l.text,'contrast',min.toFixed(2),'peak',peak.toFixed(2))
   }
   console.log(row.screen,'look '+row.edge,row.counts.join('/'),'gap',row.gap,'contrast',least.toFixed(2),row.errors)
   if(row.current){
     if(row.edge===2)assert.equal(row.image,report[n-1].image)
     if(least<4.5)row.errors.push('contrast')
   }
 }
 assert.equal(report.length,options?9:6)
 report.forEach(r=>assert.deepEqual(r.errors,[]))
}
async function run(){
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
   const p=await browser.newPage({viewport:options?{width:1275,height:2808}:{width:2534,height:952}})
   p.on('pageerror',e=>{throw e})
   await p.goto(url+'?sheet&set='+set)
   await ready(p)
   const shot=await p.locator('main').screenshot()
   if(preview)fs.writeFileSync(file,shot)
   await checkEdges(p)
   await check(p,shot)
   await p.setViewportSize({width:393,height:852})
   for(const id of ['discover','place','ticket']){
     await p.goto(url+'?set='+set+'#'+id)
     await ready(p)
     const test=await p.locator('article').evaluate(a=>{
       const b=a.querySelector('footer,nav'),s=a.querySelector('section,.feed')
       s.scrollTop=s.scrollHeight
       return [b.getBoundingClientRect().top-s.getBoundingClientRect().bottom,a.getBoundingClientRect().height,a.parentElement.className]
     })
     assert.deepEqual(test,[24,852,'option-2'])
   }
   if(!preview){
     const original=PNG.sync.read(fs.readFileSync(file)),final=PNG.sync.read(shot)
     assert.equal(original.data.length,final.data.length)
     let error=0
     for(let i=0;i<final.data.length;i++)error+=Math.abs(original.data[i]-final.data[i])
     assert(error/final.data.length<.01,'Review the new preview first')
     fs.writeFileSync(join(__dirname,'../../.concepts/gems',name),shot)
   }
   console.log(preview?'Preview checked':'Export matches review')
 }finally{await browser.close()}
}
run().catch(e=>{console.error(e);process.exitCode=1})
