const {chromium}=require('playwright')
const {pathToFileURL}=require('node:url')
const path=require('node:path')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const {PNG}=require('pngjs')
const preview=process.argv.includes('--preview')
const url=pathToFileURL(path.join(__dirname,'a7.html')).href+'?sheet&set='
const dir=path.resolve(__dirname,'../../.concepts/gems')
async function load(p,set){
 await p.goto(url+set)
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
}
async function checkContrast(page,shot){
 const bounds=await page.locator('article').evaluateAll(phones=>phones.map(phone=>{
   const nodes=document.createTreeWalker(phone,NodeFilter.SHOW_TEXT),lines=[]
   for(let t=nodes.nextNode();t;t=nodes.nextNode()){
     if(!t.textContent.trim()||t.parentElement.closest('svg'))continue
     const range=document.createRange()
     range.selectNodeContents(t)
     for(const {left,top,right,bottom} of range.getClientRects()){
       const color=getComputedStyle(t.parentElement).color.match(/\d+/g).map(Number)
       lines.push({left,top,right,bottom,color,text:t.textContent.trim()})
     }
   }
   return lines
 }))
 const mask=await page.addStyleTag({content:'article *{-webkit-text-fill-color:transparent!important}'})
 const bg=PNG.sync.read(await page.locator('main').screenshot()),fg=PNG.sync.read(shot)
 await mask.evaluate(e=>e.remove())
 const linear=Array.from({length:256},(_,k)=>k<11?k/3294.6:((k/255+.055)/1.055)**2.4)
 const lum=(im,k)=>.05+.2126*linear[im.data[k]]+.7152*linear[im.data[k+1]]+.0722*linear[im.data[k+2]]
 // Use rendered glyph interiors to pick up any fading applied to their parent.
 for(const [i,lines] of bounds.entries()){
   let worst=Infinity
   for(const line of lines){
     let peak=1,minimum=21
     const nominal=lum({data:line.color},0)
     for(let x=Math.ceil(line.left);x<line.right;x++)for(let y=Math.ceil(line.top);y<line.bottom;y++){
       const k=(y*bg.width+x)*4,v=lum(fg,k)/lum(bg,k)
       peak=Math.max(peak,v,1/v)
       const ratio=nominal/lum(bg,k)
       minimum=Math.min(minimum,Math.max(ratio,1/ratio))
     }
     if(Math.min(minimum,peak)<4.5)console.warn(i,line.text,minimum,peak)
     worst=Math.min(worst,minimum,peak)
   }
   console.log('Phone',i,'minimum nominal or rendered line peak contrast',worst.toFixed(2))
   assert(worst>=4.5)
 }
}
function compareColumn(shot,baseline){
 const a=PNG.sync.read(shot),b=PNG.sync.read(baseline)
 for(const [x,y] of [[834,76],[1243,944]]){
  let delta=0
  for(let i=0;i<852;i++){
   const j=((i+y)*a.width+24)*4,k=((i+16)*b.width+x)*4
   for(let u=0;u<393*4;u++)delta+=Math.abs(a.data[j+u]-b.data[k+u])
  }
  const mean=delta/(393*852*3)
  console.log('Column 0 mean absolute channel difference',mean,'of 255')
  assert(mean<.2,'Column 0 drift')
 }
}
;(async()=>{
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const p=await browser.newPage({viewport:{width:2470,height:884}})
  p.on('pageerror',error=>{throw error})
  await load(p,'path')
  assert(await p.locator('.discover').evaluate(a=>getComputedStyle(a,'::after').content==='none'&&getComputedStyle(a.querySelector('nav')).borderTopWidth==='0px'))
  const baseline=await p.locator('main').screenshot()
  if(preview)fs.writeFileSync('/private/tmp/white-path-check.png',baseline)
  await p.setViewportSize({width:1692,height:1820})
  await load(p,'buttons')
  const summary=await p.locator('article').evaluateAll(phones=>phones.map(a=>{
   const rect=a.getBoundingClientRect(),f=a.querySelector('footer')
   const rel=e=>{const r=e.getBoundingClientRect();return [r.x-rect.x,r.y-rect.y,r.width,r.height]}
   const actions=Array.from(f.children,rel)
   const fit=Array.from(a.querySelectorAll('button,input,[role=slider]')).every(b=>b.offsetWidth>=44&&b.offsetHeight>=44&&b.offsetWidth>=b.scrollWidth-1)
   const counts=['.filled','.quiet','.chip','input[switch]','.symbol','[role=slider]'].map(s=>a.querySelectorAll(s).length)
   const above=Array.from(a.querySelectorAll('section button,section input,section [role=slider]')).every(b=>{
     const [x,y,w,h]=rel(b)
     return actions.every(([l,t,r])=>x+w<=l||x>=l+r||y+h<=t)
   })
   return {counts,above,size:[rect.width,rect.height],fit,actions,image:a.querySelector('.hero img').src,
    layout:Array.from(a.querySelectorAll('aside,.hero,h1,.copy,section,section>*'),rel)}
  }))
  assert.equal(summary.length,8)
  summary.forEach((phone,i)=>{
    assert.deepEqual(phone.counts,i%2?[1,1,3,1,0,1]:[1,1,0,0,3,0])
    assert(phone.above)
    assert.deepEqual(phone.size,[393,852]);assert(phone.fit)
    assert.deepEqual(phone.layout,summary[i%2].layout)
    assert.equal(phone.image,summary[i%2].image)
    const [quiet,primary]=phone.actions
    assert.equal(primary[3],56)
    assert(quiet[0]+quiet[2]<=primary[0]||quiet[1]+quiet[3]<=primary[1])
    if(i>=2)assert.equal(primary[2],345)
  })
  const shot=await p.locator('main').screenshot()
  const f='/private/tmp/a8-buttons-check.png'
  if(preview)fs.writeFileSync(f,shot)
  compareColumn(shot,baseline)
  await checkContrast(p,shot)
  // Verify the live sunrise colours track the same time control as the photo.
  for(const index of [2,3]){
   const sky=p.locator('.option-'+index+' .sky')
   const band=sky.locator('.skyband')
   await band.press('Home')
   assert.equal(await sky.locator('h1').innerText(),'5:00 AM')
   assert.equal(await sky.evaluate(a=>a.style.getPropertyValue('--dawn')),'100%')
   await band.press('End')
   assert.equal(await sky.locator('h1').innerText(),'11:00 AM')
   assert.equal(await sky.evaluate(a=>a.style.getPropertyValue('--daylight')),'100%')
  }
  if(!preview){
   const reviewed=PNG.sync.read(fs.readFileSync(f)),final=PNG.sync.read(shot)
   assert.equal(reviewed.width,final.width)
   assert.equal(reviewed.height,final.height)
   let delta=0
   for(let k=0;k<final.data.length;k++)delta+=Math.abs(reviewed.data[k]-final.data[k])
   console.log('Mean channel drift from review',delta/final.data.length)
   assert(delta/final.data.length<.01,'Review changed preview before exporting')
   fs.writeFileSync(path.join(dir,'A8-buttons.png'),shot)
  }
  console.log('8 × 393×852. Same images and content geometry. Column 0 checked against the restored path. '+(preview?'Preview':'Export')+' complete.')
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
