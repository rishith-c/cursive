// Node, Chrome, Playwright and pngjs. Run with 16, 17 or 18, then --final after review.
const {chromium}=require('playwright')
const {PNG}=require('pngjs')
const {join,resolve,sep}=require('node:path')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const id=process.argv[2],name={16:'A16-fade',17:'A17-sunpath',18:'A18-bar'}[id]
assert(name,'Choose 16, 17 or 18')
const fixture=id==='16'&&process.argv.find(s=>['white','dark'].includes(s))
const draft='/private/tmp/'+name+(fixture?'-'+fixture:'')+'.png'
const linear=Array.from({length:256},(_,v)=>v<11?v/3294.6:((v/255+.055)/1.055)**2.4)
const lum=(d,i=0)=>.05+.2126*linear[d[i]]+.7152*linear[d[i+1]]+.0722*linear[d[i+2]]
async function run(){
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const p=await browser.newPage({viewport:{width:1692,height:1000}})
  const errors=[]
  p.on('pageerror',e=>errors.push(e.message))
  await p.route('**/*',route=>{
   const url=new URL(route.request().url()),path=resolve(__dirname,'.'+url.pathname)
   if(url.host!=='preview.test'||!path.startsWith(__dirname+sep)||!fs.existsSync(path))return route.abort()
   return route.fulfill({path})
  })
  await p.goto('http://preview.test/a'+id+'.html'+(fixture?'?test='+fixture:''))
  await p.evaluate(()=>Promise.all([window.ready,document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
  const sheet=await p.locator('main').screenshot()
  const final=!fixture&&process.argv.includes('--final')
  if(!final)fs.writeFileSync(draft,sheet)
  const texts=await p.evaluate(()=>{
   const labels=Array.from(document.querySelectorAll('figcaption'),e=>e.innerText)
   if(labels.join('/')!=='Current/1/2/3')throw Error('Option numbering')
   const samples=[]
   document.querySelectorAll('figure').forEach((f,i)=>{
    for(const button of f.querySelectorAll('button,[role=slider]')){
     if(button.offsetWidth<44||button.offsetHeight<44)throw Error('Tap target')
    }
    const w=document.createTreeWalker(f,NodeFilter.SHOW_TEXT)
    for(let t=w.nextNode();t;t=w.nextNode()){
     const el=t.parentNode
     if(!t.textContent.trim()||el.closest('figcaption,svg')||el.checkVisibility({opacityProperty:true})===false)continue
     const r=document.createRange()
     r.selectNodeContents(t)
     for(const rect of r.getClientRects()){
      const {x,y,width,height}=rect
      const scroll=el.closest('.scroller')?.getBoundingClientRect()
      if(!width||!height||scroll&&(y+height<=scroll.top||y>=scroll.bottom))continue
      samples.push({i,x,y,width,height,ink:getComputedStyle(el).color.match(/\d+/g).map(Number),text:t.textContent})
     }
    }
   })
   return samples
  })
  if(fixture)console.log(fixture,'lower photo luminance',await p.locator('.v1 .sample').evaluateAll(bs=>bs.map(b=>b.dataset.luma)))
  const mask=await p.addStyleTag({content:'figure *{-webkit-text-fill-color:transparent!important}'})
  const bg=PNG.sync.read(await p.locator('main').screenshot())
  await mask.evaluate(e=>e.remove())
  if(id==='16'){
    const cards=await p.locator('.v1 .sample').evaluateAll(bs=>bs.map(b=>b.getBoundingClientRect().toJSON()))
    for(const card of cards)for(let y=Math.ceil(card.bottom)-12;y<card.bottom;y++)
     for(let x=Math.floor(card.left)-1;x<card.right+1;x++)
       if(lum(bg.data,4*(y*bg.width+x))<.35)errors.push('Clip edge '+x+','+y)
  }
  const min=[21,21,21,21]
  for(const t of texts){
    let ratio=21
    const ink=lum(t.ink)
    for(let y=Math.ceil(t.y);y<t.y+t.height;y++)for(let x=Math.ceil(t.x);x<t.x+t.width;x++){
     const l=lum(bg.data,4*(y*bg.width+x))
     ratio=Math.min(ratio,Math.max(l/ink,ink/l))
    }
    if(ratio<4.5&&(!fixture||t.i===1))errors.push([t.i,t.text,ratio.toFixed(2)])
    min[t.i]=Math.min(min[t.i],ratio)
  }
  console.log(name,bg.width,bg.height,'minimum text contrast',min.map(n=>n.toFixed(2)),errors)
  assert(texts.length>=12)
  assert.deepEqual(errors,[])
  await p.evaluate(()=>window.checkReview?.())
  if(final){
    const reviewed=fs.readFileSync(draft),a=PNG.sync.read(reviewed),b=PNG.sync.read(sheet)
    assert(a.width===b.width&&a.height===b.height)
    let sum=0,max=0
    a.data.forEach((v,i)=>{const d=Math.abs(v-b.data[i]);sum+=d;max=Math.max(max,d)})
    assert(max<=2&&sum/a.data.length<.01,'Review changed pixels before export')
    fs.writeFileSync(join(__dirname,'../../.concepts/gems',name+'.png'),reviewed)
  }
 }finally{await browser.close()}
}
run().catch(e=>{console.error(e);process.exitCode=1})
