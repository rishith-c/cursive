// Local only. Supply a sheet number from 23 through 27. One board per size, no external asset requests.
const {chromium}=require('playwright')
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const id=process.argv[2]==='23b'?'23b':Number(process.argv[2])
assert([23,'23b',24,25,26,27].includes(id))
const screens=[[402,874],[375,667],[440,956],[320,568]]
async function review(){
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const p=await browser.newPage({viewport:{width:1500,height:1000},reducedMotion:'reduce'})
  const errors=[]
  p.on('pageerror',e=>errors.push(e.message))
  await p.route('**/*',route=>{
    const url=new URL(route.request().url()),file=path.resolve(__dirname,'.'+url.pathname)
    if(url.host!=='preview.test'||!file.startsWith(__dirname+path.sep)||!fs.existsSync(file))return route.abort()
    return route.fulfill({path:file})
  })
  for(const big of [false,true])for(const [width,height] of screens){
   await p.goto('http://preview.test/a'+id+'.html?sheet&width='+width+'&height='+height+(big?'&big':''))
   await p.evaluate(()=>window.ready)
   assert.deepEqual(errors,[])
   const suffix=(width===402&&!big?'':'-'+width+(big?'-big':''))
   const shot='/private/tmp/'+(process.argv.includes('--verify')?'check-':'')+'A'+id+suffix+'.png'
   if(!big||[375,440].includes(width))await p.locator('main').screenshot({path:shot})
   const result=await p.evaluate(({width,height,id})=>{
    const fail=[],sizes=[]
    const rect=e=>e.getBoundingClientRect()
    const phones=Array.from(document.querySelectorAll('article'))
    phones.forEach((a,i)=>{
     const vp=a.querySelector('.viewport'),page=a.querySelector('.page'),r=rect(a)
     if(r.width!==width||r.height!==height||vp.scrollWidth>width+1)fail.push([i,'width',vp.scrollWidth])
     sizes.push(vp.scrollHeight)
     if(/\bLoading\b/i.test(a.innerText)||a.querySelectorAll('.primary').length>1)fail.push([i,'content'])
     const walker=document.createTreeWalker(page,NodeFilter.SHOW_TEXT)
     const fonts=new Set()
     for(let t=walker.nextNode();t;t=walker.nextNode()){
       if(!t.textContent.trim()||t.parentNode.closest('aside,svg')||!t.parentNode.checkVisibility({opacityProperty:true,visibilityProperty:true}))continue
       const range=document.createRange()
       range.selectNodeContents(t)
       fonts.add(getComputedStyle(t.parentNode).fontSize)
       for(const line of range.getClientRects()){
         const edge=rect(vp).bottom
         if(line.width&&(line.left<r.left-1||line.right>r.right+1||line.bottom>rect(page).bottom+1||(line.top<edge-.5&&line.bottom>edge+.5)))fail.push([i,t.textContent.slice(0,18),'clipped'])
       }
     }
     if(fonts.size>3)fail.push([i,'type',...fonts])
     const controls=Array.from(page.querySelectorAll('button,a,input')).filter(e=>e.checkVisibility({opacityProperty:true,visibilityProperty:true}))
     controls.forEach((b,k)=>{
       const t=rect(b)
       if(t.width<44||t.height<44)fail.push([i,b.textContent,'target'])
       for(const c of controls.slice(k+1)){
         const u=rect(c)
         if(Math.min(u.right,t.right)-Math.max(u.left,t.left)>1&&Math.min(u.bottom,t.bottom)-Math.max(u.top,t.top)>1)fail.push([i,'overlap',b.textContent,c.textContent])
       }
     })
     if(id===25&&width>=375&&height>=800&&!document.documentElement.hasAttribute('data-big')&&a.dataset.step!=='skip'){
       const gap=rect(a.querySelector('nav')).top-rect(a.querySelector('.nearby')).bottom
       if(gap<23.9)fail.push([i,'nav clearance',gap])
     }
     if(id===27){
       const toggle=a.querySelector('[role=switch]')
       const checked=()=>toggle.getAttribute('aria-checked')==='true'
       const foot=rect(a.querySelector('footer')),credit=rect(a.querySelector('.credit'))
       if(foot.top-credit.bottom<23.9)fail.push([i,'action clearance'])
       if(checked()!==(a.dataset.step!=='off'))fail.push([i,'state'])
       if(a.dataset.step==='confirm'&&!a.querySelector('.confirmed svg').checkVisibility({opacityProperty:true,visibilityProperty:true}))fail.push([i,'confirmation mark'])
       if(!document.documentElement.hasAttribute('data-big')&&foot.bottom>rect(vp).bottom+.5)fail.push([i,'footer',foot.bottom-rect(vp).bottom])
       const top=rect(toggle).top
       toggle.click()
       if(checked()!==(i<3)||Math.abs(rect(toggle).top-top)>1||Math.abs(foot.top-rect(a.querySelector('footer')).top)>1)fail.push([i,'switch'])
     }
     if(id===26){
       const count=a.dataset.step==='three'?3:1
       const picks=a.querySelectorAll('.pick')
       if(picks.length!==count||new Set(Array.from(picks,e=>e.querySelector('h2').textContent)).size!==count)fail.push([i,'weekend picks'])
       if(!!a.querySelector('.more a')!==(a.dataset.step==='free'))fail.push([i,'pro link'])
     }
     if(id===24){
       if(rect(a.querySelector('.primary')).top-rect(a.querySelector('.terms')).bottom<23.9)fail.push([i,'terms'])
       if(i>=3&&(/\$/.test(a.innerText)||!a.querySelector('.primary').disabled))fail.push([i,'premature offer'])
       if(i<3){
         const [year,month]=a.querySelectorAll('.options button')
         month.click()
         if(!a.querySelector('.terms').textContent.includes('$4.99 a month'))fail.push([i,'monthly'])
         year.click()
         if(!a.querySelector('.terms').textContent.includes('$29.99 a year'))fail.push([i,'yearly'])
       }
     }
    })
    return {fail,sizes}
   },{width,height,id})
   console.log(width,big?'large':'standard',result.sizes.join(','),JSON.stringify(result.fail.slice(0,5)))
   errors.push(...result.fail)
  }
  if(id===27){
    await p.emulateMedia({reducedMotion:'no-preference'})
    await p.goto('http://preview.test/a27.html?option=3')
    await p.evaluate(()=>window.ready)
    const phases=await p.evaluate(async()=>{
      const a=document.querySelector('article'),b=a.querySelector('.watch')
      const trace=[a.dataset.step]
      const observer=new MutationObserver(()=>trace.push(a.dataset.step))
      observer.observe(a,{attributes:true,attributeFilter:['data-step']})
      b.click()
      await new Promise(resolve=>setTimeout(resolve,1300))
      b.click()
      await new Promise(resolve=>setTimeout(resolve,30))
      observer.disconnect()
      return trace
    })
    assert.deepEqual(phases,['off','press','confirm','on','off'])
  }
  assert.equal(errors.length,0)
 }finally{await browser.close()}
}
review().catch(e=>{console.error(e);process.exitCode=1})
