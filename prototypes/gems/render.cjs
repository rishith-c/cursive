const { chromium } = require('playwright')
const fs = require('node:fs')
const path = require('node:path')
const {pathToFileURL} = require('node:url')
const url = pathToFileURL(path.join(__dirname,'index.html')).href
const out = path.resolve(__dirname,'../../.concepts/gems')
async function review() {
  fs.mkdirSync(out,{recursive:true})
  const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
  try {
    const page=await browser.newPage({viewport:{width:1291,height:2668}})
    page.on('pageerror',e=>{throw e})
    for(const t of process.argv.slice(2).length ? process.argv.slice(2) : ['terrain','skins','dial','discover','plan','go','you','share','start','money']){
      await page.goto(url+'?sheet&'+(t==='T'?'type':'board='+t))
      await page.evaluate(()=>Promise.all([document.fonts.ready,...Array.from(document.images,i=>i.decode())]))
      const report=await page.evaluate(()=>Array.from(document.querySelectorAll('.phone'),p=>{
        const rect=e=>e.getBoundingClientRect()
        const f=p.querySelector('footer'), section=p.querySelector('section')
        const errors=[]
        const phone=rect(p)
        if(phone.height!==852||phone.width!==393)errors.push('phone size')
        const barrier=p.querySelector('nav,footer')
        for(const el of p.querySelectorAll('section>p,section>.line,section>.toggle,.title p,.title h1')){
          if(rect(el).left-phone.left<23.9)errors.push('zero inset '+el.className)
        }
        if(barrier)for(const el of p.querySelectorAll('section,.feed')){
          if(rect(el).bottom>rect(barrier).top+.5)errors.push('content over bar')
          for(const b of el.querySelectorAll('.toggle,.line,.claim,.place')){
            if(rect(b).top<rect(el).bottom-4 && rect(b).bottom>rect(el).bottom+1)errors.push('clipped '+b.textContent.slice(0,20))
          }
        }
        const luminance=rgb=>rgb.map(v=>v/255).map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4).reduce((v,n,i)=>v+n*[.2126,.7152,.0722][i],.05)
        for(const el of p.querySelectorAll('.primary,.stub .cardcopy b,.stub .cardcopy small')){
          const style=getComputedStyle(el)
          const lum=c=>luminance(c.match(/[0-9.]+/g).slice(0,3).map(Number))
          const ratio=lum(style.color)/lum(p.matches('.stub')&&!el.matches('.primary')?'rgb(255,248,232)':style.backgroundColor)
          if(Math.max(ratio,1/ratio)<4.5)errors.push('contrast '+el.textContent)
        }
        if(f&&section&&rect(section).bottom>rect(f).top+.5)errors.push('overlap')
        if(f)for(const b of f.querySelectorAll('button'))if(b.scrollWidth>b.clientWidth+1||b.offsetHeight>56||rect(b).right>rect(f).right+1)errors.push('label '+b.textContent)
        for(const b of p.querySelectorAll('button,input'))if(b.offsetWidth<44||b.offsetHeight<44)errors.push('target '+b.textContent)
        for(const b of p.querySelectorAll('.title,.bar,footer,.feed,nav'))if(Math.abs(rect(b).left-rect(p).left-24)>1)errors.push('margin '+b.className)
        for(const b of p.querySelectorAll('section,.line,.plate,.cardcopy,footer,.title,.result'))if(b.scrollWidth>b.clientWidth+1)errors.push('overflow '+b.className)
        for(const b of p.querySelectorAll('section,.line,.options,footer,.person,.result,.rings,.seats,.links,.toggle,.chips,.feed'))if(!['normal','0px','4px','8px','12px','16px','24px','32px','48px','64px'].includes(getComputedStyle(b).columnGap))errors.push('gap '+b.className)
        return errors.length?[p.classList[1],...errors]:null
      }).filter(Boolean))
      console.log(t,JSON.stringify(report))
      if(report.length){process.exitCode=1;continue}
      await page.locator('main').screenshot({path:path.join(out,(t==='T'?t:'A2-'+t)+'.png')})
    }
  } finally {await browser.close()}
}
review().catch(err=>{console.error(err);process.exitCode=1})
