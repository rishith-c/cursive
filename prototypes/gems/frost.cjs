const {chromium}=require('playwright')
const path=require('node:path')
const {pathToFileURL}=require('node:url')
const {PNG}=require('pngjs')
const assert=require('node:assert/strict')
const fs=require('node:fs')
const url=pathToFileURL(path.join(__dirname,'path.html')).href+'?sheet&frost'
const sheets=path.resolve(__dirname,'../../.concepts/gems')
const preview=process.argv.includes('--preview')
function light(rgb){
 return rgb.reduce((sum,c,i)=>{
  const s=c/255
  return sum+[.2126,.7152,.0722][i]*(s<=.04045?s/12.92:((s+.055)/1.055)**2.4)
 },0)
}
async function checkText(page){
 // Sample every pixel behind each text fragment, including status, controls and captions.
 const boxes=await page.evaluate(()=>{
   const boxes=[]
   document.querySelectorAll('article').forEach((phone,index)=>{
    const walk=document.createTreeWalker(phone,NodeFilter.SHOW_TEXT)
    for(let node=walk.nextNode();node;node=walk.nextNode()){
     const text=node.textContent.trim()
     if(!text)continue
     const color=getComputedStyle(node.parentElement).color.match(/\d+/g).map(Number)
     const r=document.createRange();r.selectNodeContents(node)
     for(const {x,y,width,height} of r.getClientRects()){
      if(width&&height)boxes.push({index,text,x,y,width,height,color})
     }
    }
   })
   return boxes
 })
 const hide=await page.addStyleTag({content:'article *{-webkit-text-fill-color:transparent!important}'})
 const bg=PNG.sync.read(await page.screenshot())
 await hide.evaluate(e=>e.remove())
 const minima=[21,21,21,21]
 for(const b of boxes){
   const fg=light(b.color)
   let worst=21
   for(let x=Math.ceil(b.x);x<b.x+b.width;x++)for(let y=Math.ceil(b.y);y<b.y+b.height;y++){
    const pos=(y*bg.width+x)*4
    const l=light([...bg.data.subarray(pos,pos+3)])
    worst=Math.min(worst,(Math.max(l,fg)+.05)/(Math.min(l,fg)+.05))
   }
   minima[b.index]=Math.min(worst,minima[b.index])
   if(worst<4.5)console.log(b.index+1,b.text,worst.toFixed(2))
 }
 console.log('Text rectangles',boxes.length,'minima per phone',minima)
 if(!preview)assert(minima.every(v=>v>=4.5))
}
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
   const page=await browser.newPage({viewport:{width:1652,height:920}})
   page.on('pageerror',e=>{throw e})
   await page.goto(url)
   await page.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
   assert.equal(await page.locator('article').count(),4)
   assert(await page.locator('article button,article input,[role=slider]').evaluateAll(bs=>bs.every(b=>b.offsetWidth>=44&&b.offsetHeight>=44)))
   await checkText(page)
   // Keep the comparison pixel-identical even at antialiased corners.
   await page.locator('article').first().evaluate(a=>{
    const original=document.createElement('div')
    original.className='original'
    original.innerHTML='<img alt="A4 place" style="left:-1243px" src="../../.concepts/gems/A4-path.png">'
    a.replaceWith(original)
    return original.firstChild.decode()
   })
   const sheet=await page.locator('main').screenshot()
   const im=PNG.sync.read(sheet),a4=PNG.sync.read(fs.readFileSync(path.join(sheets,'A4-path.png')))
   for(let y=0;y<852;y++){
    const a=((y+52)*im.width+16)*4,b=((y+16)*a4.width+1243)*4
    assert(im.data.subarray(a,a+393*4).equals(a4.data.subarray(b,b+393*4)),'A4 place row '+y)
   }
   await page.locator('.skyband').click({position:{x:276,y:24}})
   assert.equal(await page.locator('.sky h1').innerText(),'9:48 AM')
   const out=preview?'/private/tmp/a6-preview.png':path.join(sheets,'A6-frost.png')
   fs.writeFileSync(out,sheet)
   console.log(out)
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
