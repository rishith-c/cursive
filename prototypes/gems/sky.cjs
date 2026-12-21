const {chromium}=require('playwright')
const path=require('node:path')
const {pathToFileURL}=require('node:url')
const assert=require('node:assert/strict')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
 const p=await browser.newPage({viewport:{width:1652,height:884}})
 p.on('pageerror',e=>{throw e})
 await p.goto(pathToFileURL(path.join(__dirname,'sky.html')).href)
 await p.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
 for(const a of await p.locator('article').all()){
   assert.equal(await a.locator('footer button').count(),2)
   assert.equal(await a.locator('input[switch]').count(),1)
   assert.equal(await a.locator('[aria-pressed=true]').count(),1)
   assert(await a.locator('button').evaluateAll(bs=>bs.every(b=>b.offsetHeight>=44&&b.scrollWidth<=b.offsetWidth+1)))
 }
 await p.locator('main').screenshot({path:path.resolve(__dirname,'../../.concepts/gems/A3-sky.png')})
 for(const a of await p.locator('article').all()){
  const scrub=a.locator('.rail,.strip,.charts')
  await scrub.click({position:{x:280,y:20}})
  await a.locator('footer button:last-child').click()
  assert.match(await a.locator('footer button:last-child').innerText(),/9:52/)
  await a.locator('input').click()
  assert(await a.locator('input').isChecked())
 }
 console.log('Three Sky treatments verified')
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
