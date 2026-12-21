const {chromium}=require('playwright')
const path=require('node:path')
const {pathToFileURL}=require('node:url')
const {PNG}=require('pngjs')
const assert=require('node:assert/strict')
const fs=require('node:fs')
const url=pathToFileURL(path.join(__dirname,'path.html')).href
const sheets=path.resolve(__dirname,'../../.concepts/gems')
const expected=[[0,3,3,0],[0,2,3,0],[1,1,0,0],[1,1,0,0],[1,1,0,0]]
const preview=process.argv.includes('--preview')
const luma=rgb=>rgb.reduce((sum,v,i)=>{
 const s=v/255
 return sum+[.2126,.7152,.0722][i]*(s<=.04045?s/12.92:((s+.055)/1.055)**2.4)
},0)
async function check(p){
 const results=await p.locator('article').evaluateAll(phones=>phones.map(phone=>{
   const all=s=>Array.from(phone.querySelectorAll(s))
   const counts=['.filled','.quiet','.chip','input[switch]'].map(s=>all(s).length)
   const errors=[]
   for(const b of all('button,input')){
     if(b.offsetHeight<44||b.offsetWidth<44||b.scrollWidth>b.offsetWidth+1)errors.push('target '+b.dataset.do)
     if(b.matches('.quiet,.chip')&&getComputedStyle(b).backgroundColor!=='rgba(0, 0, 0, 0)')errors.push('text action')
     if(b.matches('.filled')&&getComputedStyle(b).backgroundColor!=='rgb(20, 43, 72)')errors.push('primary')
   }
   const body=phone.querySelector('section')
   if(body&&body.scrollHeight>body.clientHeight+1)errors.push('overflow')
   return {phone:phone.className,counts,errors}
 }))
 console.table(results.map(r=>({...r,counts:r.counts.join('/')})))
 assert.deepEqual(results.map(r=>r.counts),expected)
 for(const r of results)assert.deepEqual(r.errors,[])
 // Hide the glyphs only. Read the actual backdrop at every pixel in each text box.
 const zones=await p.evaluate(()=>{
   const out=[]
   for(const a of document.querySelectorAll('article')){
    const walk=document.createTreeWalker(a,NodeFilter.SHOW_TEXT)
    for(let t=walk.nextNode();t;t=walk.nextNode()){
     const el=t.parentElement
     if(!t.textContent.trim()||!el.closest('.city,.examples,.news,header,.copy,nav,.destination:first-child,.place section,.flight'))continue
     const r=document.createRange();r.selectNodeContents(t)
     const rgb=getComputedStyle(el).color.match(/\d+/g).map(Number)
     for(const {x,y,width,height} of r.getClientRects()){
      if(width&&height)out.push({x,y,width,height,rgb,name:t.textContent.trim(),phone:a.className})
     }
    }
   }
   return out
 })
 const hide=await p.addStyleTag({content:'article *{-webkit-text-fill-color:transparent!important}'})
 const im=PNG.sync.read(await p.screenshot())
 await hide.evaluate(e=>e.remove())
 let worst=21
 for(const z of zones){
  let ratio=21
  for(let x=Math.ceil(z.x);x<z.x+z.width;x++)for(let y=Math.ceil(z.y);y<z.y+z.height;y++){
    const i=(im.width*y+x)*4,bg=luma([...im.data.slice(i,i+3)]),fg=luma(z.rgb)
    ratio=Math.min(ratio,(Math.max(fg,bg)+.05)/(Math.min(fg,bg)+.05))
  }
  if(ratio<4.5)console.log(z.phone,z.name,ratio.toFixed(2))
  worst=Math.min(worst,ratio)
 }
 console.log('Minimum contrast',worst,'across',zones.length,'text rectangles')
 if(!preview)assert(worst>=4.5)
}
async function exercise(p){
 await p.goto(url+'?fix=A&noPlan')
 assert.equal(await p.locator('.news').count(),0)
 await p.goto(url+'?fix=A')
 await p.locator('.news button').click()
 assert.equal(await p.locator('.ticket').getAttribute('data-skin'),'Navy')
 const land=()=>p.locator('canvas').evaluate(c=>c.toDataURL())
 const start=await land()
 await p.locator('.flight').click()
 await p.waitForTimeout(300)
 assert.notEqual(await land(),start)
 await p.waitForTimeout(1600)
 assert.equal(await land(),start)
 await p.goto(url+'?fix=B')
 assert.equal(await p.locator('nav,.friends,.news').count(),0)
 await p.locator('.plans').click()
 assert.equal(await p.locator('.ticket').count(),1)
}
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
   const page=await browser.newPage({viewport:{width:3288,height:920}})
   const phone=await browser.newPage({viewport:{width:393,height:852}})
   for(const p of [page,phone]){
     p.on('pageerror',e=>{throw e})
     p.setDefaultTimeout(5000)
   }
   await page.goto(url+'?sheet&fix=A')
   await page.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
   await check(page)
   if(!preview)await exercise(phone)
   const sheet=await page.locator('main').screenshot()
   const im=PNG.sync.read(sheet)
   const before=PNG.sync.read(fs.readFileSync(path.join(sheets,'A4-path.png')))
   for(const [index,x] of [[0,425],[3,2061],[5,1243]]){
    for(let y=0;y<852;y++){
     const a=((y+52)*im.width+16+409*index)*4,b=((y+16)*before.width+x)*4
     assert(im.data.subarray(a,a+393*4).equals(before.data.subarray(b,b+393*4)),'A4 crop '+index+' row '+y)
    }
   }
   const output=preview?'/private/tmp/a5-preview.png':path.join(sheets,'A5-fix.png')
   fs.writeFileSync(output,sheet)
   console.log(output)
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
