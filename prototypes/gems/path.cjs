const {chromium}=require('playwright')
const sharp=require('sharp')
const {PNG}=require('pngjs')
const {join}=require('node:path')
const {pathToFileURL}=require('node:url')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const url=pathToFileURL(join(__dirname,'path.html')).href
async function ready(p){
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
}
const lin=Array.from({length:256},(_,k)=>k<11?k/3294.6:((k/255+.055)/1.055)**2.4)
const lum=(data,k=0)=>.05+.2126*lin[data[k]]+.7152*lin[data[k+1]]+.0722*lin[data[k+2]]
async function checkEdges(p){
 const crops=await p.locator('article[data-period=sunrise]:not(.sky)').evaluateAll(phones=>phones.map(a=>{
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
   const screen=a.classList[0]
   const box=a.getBoundingClientRect(),bar=sel('footer,nav'),flow=sel('.feed,section')
   const gap=bar.getBoundingClientRect().top-flow.getBoundingClientRect().bottom
   const counts=['.filled','.quiet','.chip','nav button','input','.symbol','[role=slider]'].map(s=>all(s).length)
   const errors=[]
   if(box.width!==393||box.height!==852||counts[0]>1)errors.push('bounds or primary count')
   if(gap<24)errors.push('bar clearance')
   if(!sel('.feed')&&flow.scrollHeight>flow.clientHeight)errors.push('overflow '+(flow.scrollHeight-flow.clientHeight))
   if(sel('nav')&&(getComputedStyle(a,'::after').content!=='none'||getComputedStyle(bar).borderTopWidth!=='0px'))errors.push('navigation backing')
   const rects=[]
   for(const b of all('button,input,[role=slider]')){
     const r=b.getBoundingClientRect()
     if(r.width<44||r.height<44||(!b.matches(".skyband")&&b.scrollWidth>b.clientWidth+1))errors.push('target '+b.dataset.do)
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
   if(sel('input[placeholder]'))line(sel('input[placeholder]').getBoundingClientRect(),getComputedStyle(sel('input'),'::placeholder').color.match(/\d+/g).map(Number),'Ask field')
   return {screen,gap,counts,errors,lines}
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
   console.log(row.screen,row.counts.join('/'),'gap',row.gap,'contrast',least.toFixed(2),row.errors)
   if(least<4.5)row.errors.push('contrast')
 }
 assert.equal(report.length,6)
 report.forEach(r=>assert.deepEqual(r.errors,[]))
}
async function run(){
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
   const p=await browser.newPage({viewport:{width:2470,height:884}})
   p.setDefaultTimeout(6000)
   p.on('pageerror',e=>{throw e})
   await p.goto(url+'?sheet')
   await ready(p)
   const shot=await p.locator('main').screenshot()
   fs.writeFileSync('/private/tmp/cursive-path-check.png',shot)
   await checkEdges(p)
   await check(p,shot)
   await p.setViewportSize({width:393,height:852})
   await p.goto(url)
   await p.locator('form input').press('Enter')
   await p.locator('.result').first().click()
   await p.locator('footer .filled').click()
   const strip=p.locator('.skyband')
   await strip.press('End')
   await strip.press('PageDown')
   for(let i=0;i<6;i++)await strip.press('ArrowDown')
   await strip.press('ArrowRight')
   assert.equal(await p.locator('h1').textContent(),'5:05 PM')
   await p.locator('footer .filled').press('Enter')
   assert.match(await p.locator('.ticket .copy p').innerText(),/5:05 PM/)
   await p.locator('footer .filled').click()
   await p.locator('.invite footer .filled').click()
   assert.match(await p.locator('#notice').innerText(),/No invites sent/)
   await p.goto(url+'#matches')
   await p.getByText('None of these').click()
   await p.getByLabel('Place name').fill('Muir')
   assert.equal(await p.locator('.suggest .pick').count(),2)
   await p.locator('.suggest .pick').first().click()
   await p.getByText('Muir Woods saved').waitFor()
   console.log('Path, PM ticket and compact Reel search passed.')
 }finally{await browser.close()}
}
module.exports={check,ready,url}
if(require.main===module)run().catch(e=>{console.error(e);process.exitCode=1})
