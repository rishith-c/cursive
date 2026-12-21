// Render the selected review only after checking the full-size draft.
const {chromium}=require('playwright')
const {PNG}=require('pngjs')
const {join}=require('node:path')
const {pathToFileURL}=require('node:url')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const draft='/private/tmp/a15-plans-check.png'
async function run(){
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const p=await browser.newPage({viewport:{width:1275,height:948}})
  p.on('pageerror',e=>{throw e})
  await p.goto(pathToFileURL(join(__dirname,'a15.html')).href)
  await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
  const sheet=await p.locator('main').screenshot()
  const preview=process.argv.includes('--preview')
  if(preview)fs.writeFileSync(draft,sheet)
  const report=await p.locator('article').evaluateAll(phones=>phones.map((a,i)=>{
    const all=s=>Array.from(a.querySelectorAll(s))
    const r=a.getBoundingClientRect(),bar=a.querySelector('nav').getBoundingClientRect()
    const errors=[]
    if(r.top!==24||r.width!==393||r.height!==852||bar.height!==60||r.bottom-bar.bottom!==25)errors.push('geometry')
    if(a.nextElementSibling.textContent!==String(i+1)||a.querySelector('[aria-current]').textContent!=='Plans')errors.push('selection')
    if(all('.filled').length||all('nav button').length!==3||all('.trip').length!==4)errors.push('control count')
    const rows=all('.trip')
    for(const [k,t] of trips.entries()){
      const text=rows[k].innerText
      for(const key of [t.place,t.at,t.moment,i===2?t.leave:t.day])if(key&&!text.includes(key))errors.push(key)
    }
    if(!a.innerText.includes(countdown)&&!a.innerText.includes(countdown.toLowerCase()))errors.push('countdown')
    if(!a.innerText.includes('Maya and Theo')||all('.face').length!==2)errors.push('crew')
    const gap=bar.top-rows.at(-1).getBoundingClientRect().bottom
    if(gap<24)errors.push('bar clearance')
    for(const b of all('button')){
      if(b.offsetWidth<44||b.offsetHeight<44||b.scrollWidth>b.clientWidth+1)errors.push('target '+b.innerText)
    }
    for(const el of all('b,small,time,strong,.company')){
      const range=document.createRange()
      range.selectNodeContents(el)
      if(el.matches('.company')?el.offsetHeight>el.querySelector('img').height:range.getClientRects().length>1)errors.push('wrap '+el.textContent)
    }
    return {option:i+1,gap,errors}
  }))
  const fg=PNG.sync.read(sheet)
  await p.addStyleTag({content:'article *{-webkit-text-fill-color:transparent!important}'})
  const bg=PNG.sync.read(await p.locator('main').screenshot())
  const linear=v=>v<11?v/3294.6:((v/255+.055)/1.055)**2.4
  const l=(img,k)=>.05+.2126*linear(img.data[k])+.7152*linear(img.data[k+1])+.0722*linear(img.data[k+2])
  const box=await p.locator('strong').boundingBox()
  let contrast=21
  for(let y=box.y;y<box.y+box.height;y++)for(let x=box.x;x<box.x+box.width;x++){
    const k=4*(Math.floor(y)*fg.width+Math.floor(x))
    if(l(fg,k)>l(bg,k)+.04)contrast=Math.min(contrast,1.05/l(bg,k))
  }
  console.log(report,'Countdown minimum contrast',contrast.toFixed(2))
  assert.equal(report.length,3)
  report.forEach(row=>assert.deepEqual(row.errors,[]))
  assert(contrast>=4.5)
  if(!preview){
    const checked=PNG.sync.read(fs.readFileSync(draft))
    assert.equal(fg.width,checked.width)
    assert.equal(fg.height,checked.height)
    let delta=0,max=0
    fg.data.forEach((v,i)=>{
      const d=Math.abs(v-checked.data[i])
      delta+=d
      max=Math.max(max,d)
    })
    console.log('Mean channel drift',delta/fg.data.length,'maximum',max)
    if(max>2||delta/fg.data.length>.01){
      fs.writeFileSync('/private/tmp/a15-plans-diff-check.png',sheet)
      throw Error('Inspect the updated draft first')
    }
    fs.writeFileSync(join(__dirname,'../../.concepts/gems/A15-plans.png'),sheet)
  }
 }finally{await browser.close()}
}
run().catch(e=>{console.error(e);process.exitCode=1})
