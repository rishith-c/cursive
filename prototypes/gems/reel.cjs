// A9 + A10. Review renders only. All images, QR and sample data are local.
const {chromium}=require('playwright')
const {pathToFileURL}=require('node:url')
const {join}=require('node:path')
const {PNG}=require('pngjs')
const assert=require('node:assert/strict')
const fs=require('node:fs')
const url=pathToFileURL(join(__dirname,'a7.html')).href
const preview='/private/tmp/'
async function ready(p){
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
}
async function audit(p){
 const report=await p.locator('article').evaluateAll(ps=>ps.map(phone=>{
  const get=s=>Array.from(phone.querySelectorAll(s))
  const sizes=['.filled','.quiet','.pick','.origin','.symbol,.dismiss','input'].map(s=>get(s).length)
  const {width,height}=phone.getBoundingClientRect(),errors=[]
  const controls=get('button,input').filter(b=>b.offsetWidth)
  controls.forEach((b,i)=>{
    if(b.offsetHeight<44||b.offsetWidth<44||b.scrollWidth>b.clientWidth+1)errors.push('Size '+b.outerHTML.slice(0,88))
    const r=b.getBoundingClientRect()
    for(const other of controls.slice(0,i)){
     const q=other.getBoundingClientRect()
     if(r.x<q.right&&r.right>q.x&&r.y<q.bottom&&r.bottom>q.y)errors.push('Overlap '+b.dataset.do)
    }
  })
  return {screen:phone.classList[0],width,height,sizes,errors}
 }))
 for(const info of report)console.log(info.screen,info.sizes.join('/'),info.errors)
 report.forEach(r=>{assert.equal(r.width,393);assert.equal(r.height,852);assert(r.sizes[0]<=1);assert.deepEqual(r.errors,[])})
}
async function review(){
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
  const p=await browser.newPage({viewport:{width:1692,height:1872}})
  p.setDefaultTimeout(5000)
  p.on('pageerror',e=>{throw e})
  for(const [set,name] of [['reel','A9-reel'],['qr','A10-ticket']]){
   await p.goto(url+'?sheet&set='+set)
   await ready(p)
   const shot=await p.locator('main').screenshot()
   fs.writeFileSync(preview+name+'.png',shot)
   const im=PNG.sync.read(shot)
   console.log(name,im.width,im.height)
   if(set==='qr'){
    const [before,after]=await Promise.all([0,1].map(i=>p.locator('article').nth(i).screenshot().then(bytes=>PNG.sync.read(bytes))))
    const stub=await p.locator('article').last().evaluate(a=>{
      const f=a.getBoundingClientRect(),s=a.querySelector('.stub').getBoundingClientRect()
      return [s.top-f.y,s.bottom-f.y]
    })
    let drift=0
    for(let y=0;y<852;y++)if(y<stub[0]||y>=stub[1]){
      for(let k=y*393*4;k<(y+1)*393*4;k++)drift+=Math.abs(before.data[k]-after.data[k])
    }
    console.log('Outside stub mean drift',drift/before.data.length)
    assert(drift/before.data.length<.02)
    await p.locator('.stub>img').last().screenshot({path:preview+'a10-code.png'})
   }
   await audit(p)
  }
  await p.goto(url+'#matches')
  await p.getByText('None of these').click()
  await p.getByLabel('Place name').fill('Muir')
  assert.equal(await p.locator('.suggest .pick').count(),2)
  await p.getByLabel('Place name').fill('Beach')
  await p.getByRole('button',{name:/Save Muir Beach/}).click()
  await p.getByText('Muir Beach saved').waitFor()
  await p.getByText('Done').click()
  assert(await p.locator('.reelSheet').isHidden())
  await p.goto(url+'#floating')
  await p.getByText('Save the link only').click()
  await p.getByText('Link saved').waitFor()
  await p.goto(url+'#swipe')
  await p.locator('.matchesList').evaluate(a=>a.scrollTo({left:400,behavior:'instant'}))
  await p.getByText('2 of 3').waitFor()
  await p.goto(url+'#finding')
  await p.getByText('Which place is it?').waitFor()
  await p.goto(url+'#reelSaved')
  await p.locator('.savedSpot .quiet').first().click()
  await p.locator('.skyband').waitFor()
  await p.goto(url+'#chat')
  await p.getByText('Packing').click()
  await p.getByText('Who brings what?').waitFor()
  console.log('Passed confirmation, typeahead, link-only, carousel, Saved, Sky and packing.')
 }finally{await browser.close()}
}
review().catch(e=>{console.error(e);process.exitCode=1})
