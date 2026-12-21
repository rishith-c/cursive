// Compact Reel picker and Saved states. No external requests.
const {chromium}=require('playwright')
const assert=require('node:assert/strict')
const {url,ready}=require('./path.cjs')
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
  await p.goto(url+'?sheet&set=reel')
  await ready(p)
  await audit(p)
  assert.equal(await p.locator('article').count(),5)
  assert.equal(await p.locator('.matchesList button').count(),3)
  await p.locator('main').screenshot({path:'/private/tmp/cursive-reel-check.png'})
  await p.setViewportSize({width:393,height:852})
  await p.goto(url+'#matches')
  await p.getByText('None of these').click()
  await p.getByLabel('Place name').fill('Muir')
  assert.equal(await p.locator('.suggest .pick').count(),2)
  await p.getByLabel('Place name').fill('Beach')
  await p.getByRole('button',{name:/Save Muir Beach/}).click()
  await p.getByText('Muir Beach saved').waitFor()
  await p.getByText('Done').click()
  assert(await p.locator('.reelSheet').isHidden())
  await p.reload()
  await p.getByText('Save the link only').click()
  await p.getByText('Link saved').waitFor()
  await p.goto(url+'#finding')
  await p.getByText('Which place is it?').waitFor()
  await p.locator('.matchesList .pick').first().click()
  await p.getByText('East Peak saved').waitFor()
  await p.goto(url+'#reelSaved')
  await p.locator('.savedSpot .quiet').first().click()
  await p.locator('.skyband').waitFor()
  await p.goto(url+'#chat')
  await p.getByText('Packing').click()
  await p.getByText('Who brings what?').waitFor()
  console.log('Passed confirmation, typeahead, link-only, compact list, Saved, Sky and packing.')
 }finally{await browser.close()}
}
review().catch(e=>{console.error(e);process.exitCode=1})
