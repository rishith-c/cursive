const {chromium}=require('playwright')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const {check,ready,url}=require('./path.cjs')
async function review(){
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const p=await browser.newPage({viewport:{width:1275,height:1872}})
  p.on('pageerror',e=>{throw e})
  await p.goto(url+'?sheet&set=daylight')
  await ready(p)
  const shot=await p.locator('main').screenshot()
  const preview='/private/tmp/a14-sky-check.png'
  if(process.argv.includes('--preview'))fs.writeFileSync(preview,shot)
  await check(p,shot)
  const errors=await p.evaluate(()=>{
    const out=[]
    const lin=x=>x<=10?x/3294.6:((x/255+.055)/1.055)**2.4
    const l=([r,g,b])=>.05+.2126*lin(r)+.7152*lin(g)+.0722*lin(b)
    for(let t=daylight.start;t<=daylight.end;t++)for(let d=0;d<3;d++){
      const rgb=daylight.weather(t,d).wash
      const fg=daylight.ink(rgb).slice(1).match(/../g).map(x=>parseInt(x,16))
      if(Math.max(l(rgb)/l(fg),l(fg)/l(rgb))<4.5)out.push([t,d])
    }
    document.querySelectorAll('article').forEach((a,i)=>{
      const [,time,day]=daylight.cases[i]
      const sel=s=>a.querySelector(s)
      const r=sel('.skyband').getBoundingClientRect(),dot=sel('.pin').getBoundingClientRect()
      if(Math.abs(r.x+r.width*(time-daylight.start)/(daylight.end-daylight.start)-dot.x-dot.width/2)>.1||
         Math.abs(r.y+daylight.curveY(time)-dot.y-dot.height/2)>.1)out.push('dot '+i)
      if(sel('h1').textContent!==daylight.clock(time)||sel('.copy p').textContent!==daylight.weather(time,day).verdict)out.push('state '+i)
      if(time===daylight.set&&!sel('.window span').textContent.includes('Day’s best window'))out.push('sunset caption')
      if(day===0&&daylight.weather(time,day).skyDetail<.85)out.push('missing photo sky')
      if(sel('.window i').hidden!==(day!==1)||!sel('.skycolor path'))out.push('forecast '+i)
    })
    return out
  })
  assert.deepEqual(errors,[])
  const band=p.locator('.skyband').first(),r=await band.boundingBox()
  await p.mouse.move(r.x+20,r.y+50)
  await p.mouse.down()
  await p.mouse.move(r.x+r.width/2,r.y+12,{steps:8})
  assert.equal(await band.getAttribute('aria-valuenow'),'736')
  await p.mouse.up()
  await band.press('Home')
  await band.press('ArrowRight')
  assert.equal(await band.getAttribute('aria-valuenow'),'358')
  await p.locator('.days button').nth(2).click()
  assert.equal(await p.locator('.window i').first().isHidden(),true)
  if(!process.argv.includes('--preview')){
    assert(shot.equals(fs.readFileSync(preview)),'Preview changed, inspect again')
    fs.writeFileSync('/private/tmp/A14-sky.png',shot)
  }
  console.log('A14 checked six sun paths, minute contrast, drag and keyboard.')
 }finally{await browser.close()}
}
review().catch(e=>{console.error(e);process.exitCode=1})
