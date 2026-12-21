const {chromium}=require('playwright')
const path=require('node:path')
const {pathToFileURL}=require('node:url')
const assert=require('node:assert/strict')
const url=pathToFileURL(path.join(__dirname,'path.html')).href
const output=path.resolve(__dirname,'../../.concepts/gems/A4-path.png')
const expected={
 discover:[0,1,3,0], results:[1,1,0,0], place:[1,1,0,0],
 sky:[1,1,3,1], ticket:[1,1,0,0], invite:[1,1,0,0]
}
async function audit(p){
 await p.goto(url+'?sheet')
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
 const audit=await p.locator('article').evaluateAll(phones=>phones.map(phone=>{
   const all=s=>Array.from(phone.querySelectorAll(s))
   const bg=b=>getComputedStyle(b).backgroundColor
   const counts=['.filled','.quiet','.chip','input[switch]'].map(s=>all(s).length)
   const errors=[]
   for(const b of all('button,input,[role=slider]')){
     if(b.offsetHeight<44||b.offsetWidth<44||b.scrollWidth>b.offsetWidth+1)errors.push('target '+(b.dataset.do||b.tagName))
     if(b.matches('.filled')&&(bg(b)!=='rgb(20, 43, 72)'||b.offsetHeight!==56))errors.push('primary')
     if(b.matches('.quiet,.chip')&&bg(b)!=='rgba(0, 0, 0, 0)')errors.push('text control')
   }
   if(all('footer .quiet').length>1||all('footer .filled').length>1)errors.push('footer')
   if(bg(phone)!=='rgb(255, 254, 250)'||phone.offsetWidth!==393||phone.offsetHeight!==852)errors.push('canvas')
   const box=phone.getBoundingClientRect()
   const bottom=phone.querySelector('footer,nav').getBoundingClientRect()
   for(const row of all('section,.copy,.feed,footer,form,nav')){
     const r=row.getBoundingClientRect()
     if(r.left-box.left!==24||box.right-r.right!==24)errors.push('margin '+row.className)
     if(row.matches('section,.feed')&&bottom.top-r.bottom<16)errors.push('inset')
   }
   for(const button of all('footer button')){
     if(parseFloat(getComputedStyle(button).fontSize)<17||button.scrollWidth>button.offsetWidth)errors.push('action label')
   }
   const section=phone.querySelector('section')
   if(section&&section.scrollHeight>section.clientHeight+1)errors.push('overflow '+(section.scrollHeight-section.clientHeight))
   return {phone:phone.className,counts,errors}
 }))
 console.log('Phone / primary / text including inline links / chip / switch')
 console.table(audit.map(a=>({...a,counts:a.counts.join(" / ")})))
 assert.deepEqual(Object.fromEntries(audit.map(a=>[a.phone,a.counts])),expected)
 for(const a of audit)assert.deepEqual(a.errors,[],a.phone+' '+a.errors.join(', '))
 assert.equal(await p.locator('.sky h1').textContent(),'7:26 AM')
}
async function exercise(p){
 await p.goto(url)
 const click=s=>p.locator(s).first().click()
 await p.locator('form input').press('Enter')
 await click('.result')
 await click('.save')
 await click('.place .filled')
 const band=p.locator('.skyband'), grade=()=>p.locator('.sky .hero img').evaluate(i=>getComputedStyle(i).filter)
 const before=await grade()
 await band.press('Home')
 assert(await p.locator('.sky .filled').isDisabled())
 await band.click({position:{x:276,y:24}})
 assert.notEqual(await grade(),before)
 assert.equal(await p.locator('h1').innerText(),'9:48 AM')
 await band.press('ArrowRight')
 assert.equal(await p.locator('h1').innerText(),'9:53 AM')
 await click('.days button:last-child')
 assert(await p.locator('.window i').isHidden())
 await click('.days button:first-child')
 assert.match(await p.locator('.window').innerText(),/Fair/)
 await click('input[switch]')
 assert(await p.locator('input[switch]').isChecked())
 await p.locator('.sky .filled').click({delay:650})
 assert.match(await p.locator('.ticket .copy p').innerText(),/Friday, Jan 1 · 9:53 AM/)
 await click('.ticket .filled')
 assert.match(await p.locator('.invite .copy p').innerText(),/Friday, Jan 1/)
 await click('[data-do=person]')
 assert.equal(await p.locator('.guest[aria-pressed=true]').count(),1)
 await click('.invite .filled')
 assert.match(await p.locator('#notice').innerText(),/No invites sent/)
}
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
   const sheet=await browser.newPage({viewport:{width:2879,height:884}})
   const phone=await browser.newPage({viewport:{width:393,height:852}})
   for(const p of [sheet,phone]){
     p.setDefaultTimeout(4000)
     p.on('pageerror',e=>{throw e})
   }
   await audit(sheet)
   await exercise(phone)
   await sheet.locator('main').screenshot({path:output})
   console.log('Verified A4 path and captured',output)
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
