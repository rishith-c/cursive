const {chromium}=require('playwright')
const {PNG}=require('pngjs')
const {pathToFileURL}=require('node:url')
const {join}=require('node:path')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const url=pathToFileURL(join(__dirname,'a7.html')).href+'?sheet&set=daylight'
const rgb=Array.from({length:256},(_,k)=>k<11?k/3294.6:((k/255+.055)/1.055)**2.4)
const lum=(a,k=0)=>.05+.2126*rgb[a[k]]+.7152*rgb[a[k+1]]+.0722*rgb[a[k+2]]
async function ready(p){
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
}
async function verify(p){
 const data=await p.evaluate(()=>{
   const phones=[...document.querySelectorAll('article')]
   const faces=[...document.querySelectorAll('.coming img,.coming .addPerson span')]
   const buttons=[...document.querySelectorAll('button,input,[role=slider]')]
   const errors=buttons.filter(b=>b.offsetWidth<44||b.offsetHeight<44||b.scrollWidth>b.offsetWidth+1&&!b.matches('.skyband')).map(b=>b.outerHTML.slice(0,96))
   const sizes=phones.map(a=>{
     const rect=a.getBoundingClientRect()
     const counts=['.filled','.quiet','.chip','[role=slider]','input[switch]'].map(s=>a.querySelectorAll(s).length)
     const ctrls=Array.from(a.querySelectorAll('button,input,[role=slider]'),b=>b.getBoundingClientRect())
     for(let i=0;i<ctrls.length;i++)for(const b of ctrls.slice(0,i)){
       const r=ctrls[i]
       if(b.left<r.right&&b.right>r.left&&b.bottom>r.top&&b.top<r.bottom)errors.push('overlap '+a.className)
     }
     return [rect.width,rect.height,...counts]
   })
   const alignment=faces.map(f=>{
     const r=f.getBoundingClientRect()
     return [r.top,r.width,r.height,f.parentElement.getBoundingClientRect().bottom]
   })
   return {sizes,errors,alignment}
 })
 console.log(data)
 assert.deepEqual(data.errors,[])
 assert.equal(data.sizes.length,4)
 data.sizes.forEach(row=>assert.deepEqual(row,[393,852,1,1,3,1,1]))
 assert.equal(data.alignment.length,5)
 data.alignment.forEach(box=>assert.deepEqual(box,data.alignment[0]))
}
async function contrast(p){
 const boxes=await p.locator('.solar .summit').evaluateAll(nodes=>nodes.map(n=>{
   const r=n.getBoundingClientRect()
   return [r.x,r.y,r.width,r.height,getComputedStyle(n).color.match(/\d+/g).map(Number)]
 }))
 const hide=await p.addStyleTag({content:'.summit{visibility:hidden}'})
 const img=PNG.sync.read(await p.screenshot({clip:{x:0,y:0,width:1692,height:200}}))
 await hide.evaluate(e=>e.remove())
 let least=21
 for(const [x,y,w,h,c] of boxes){
   for(let i=x;i<x+w;i++)for(let j=y;j<y+h;j++){
     const ratio=lum(img.data,4*(j*img.width+i))/lum(c)
     least=Math.min(least,Math.max(ratio,1/ratio))
   }
 }
 return least
}
async function main(){
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const p=await browser.newPage({viewport:{width:1692,height:1180}})
  p.on('pageerror',e=>{throw e})
  await p.goto(url)
  await ready(p)
  const sheet=await p.locator('main').screenshot()
  fs.writeFileSync('/private/tmp/A11-sky.png',sheet)
  await verify(p)
  const bands=p.locator('.solar .skyband')
  let least=21
  for(const t of [446,357,400,415,416,417,418,419,421,427,435,490,540,735,1025,1050,1053,1054,1055,1056,1070,1114]){
    for(const b of await bands.all()){
      const box=await b.boundingBox()
      await p.mouse.click(box.x+box.width*Math.min(.9999,(t-357)/757),box.y+box.height/2)
    }
    const shown=await p.locator('.solar').evaluateAll(ps=>ps.map(phone=>{
      const b=phone.querySelector('.skyband'),pin=b.querySelector('.pin').getBoundingClientRect()
      const m=+b.getAttribute('aria-valuenow'),name=phone.querySelector('h1').innerText
      const time=(Math.floor(m/60)%12||12)+':'+String(m%60).padStart(2,'0')+(m>=720?' PM':' AM')
      const r=b.getBoundingClientRect(),goal=r.x+r.width*(m-daylight.start)/(daylight.end-daylight.start)
      return [m,name===time,phone.querySelector('.copy p').innerText===daylight.weather(m,1).verdict,Math.abs(goal-pin.x-pin.width/2)<.1]
    }))
    shown.forEach(([m,...checks])=>assert(Math.abs(m-t)<=1&&checks.every(Boolean),JSON.stringify(shown)))
    const min=await contrast(p)
    console.log('Minute',t,'place contrast',min.toFixed(2))
    least=Math.min(least,min)
    if(t===735||t===357)await p.locator('main').screenshot({path:'/private/tmp/a11-'+t+'.png'})
  }
  assert(least>=4.5)
  const minimum=await p.evaluate(()=>{
    const lin=x=>x<=10?x/3294.6:((x/255+.055)/1.055)**2.4
    const l=([r,g,b])=>.05+.2126*lin(r)+.7152*lin(g)+.0722*lin(b)
    let least=21
    for(let t=daylight.start;t<=daylight.end;t++)for(const d of [0,1,2]){
      const rgb=daylight.weather(t,d).rgb
      const fg=daylight.ink(rgb).slice(1).match(/../g).map(x=>parseInt(x,16))
      least=Math.min(least,Math.max(l(rgb)/l(fg),l(fg)/l(rgb)))
    }
    return least
  })
  console.log('3 day minimum, all minutes',minimum)
  assert(minimum>=4.5)
  const pos=await bands.nth(1).boundingBox()
  await p.mouse.move(pos.x+10,pos.y+11)
  await p.mouse.down()
  await p.mouse.move(pos.x+pos.width/2,pos.y+30,{steps:12})
  await p.mouse.up()
  assert.equal(await bands.nth(1).getAttribute('aria-valuenow'),'736')
  const slim=bands.first()
  await slim.press('Home')
  await slim.press('ArrowRight')
  assert.equal(await slim.getAttribute('aria-valuenow'),'358')
  await p.locator('.treatment1 .days button').last().click()
  assert.equal(await p.locator('.treatment1 .days button').last().getAttribute('aria-pressed'),'true')
  console.log('Drag position, day selection, key control and header contrast passed.')
 }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})
