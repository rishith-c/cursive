// Seek the actual browser transitions at a fixed frame rate, including GPU draws.
const {chromium}=require('playwright')
const {spawn}=require('node:child_process')
const {once}=require('node:events')
const {pathToFileURL}=require('node:url')
const path=require('node:path')
const fs=require('node:fs')
async function record(){
 const out=path.resolve(__dirname,'../../.concepts/gems')
 fs.mkdirSync(out,{recursive:true})
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
 try{
 const p=await browser.newPage({viewport:{width:393,height:852},deviceScaleFactor:2})
 p.on('pageerror',e=>{throw e})
 await p.goto(pathToFileURL(path.join(__dirname,'index.html')).href)
 await p.evaluate(async()=>{
   const pictures=['fog','ridge','mist','walk','gold','look','forest','grove','road','rock','sun','person0','person1','person2','person3','person5'].map(s=>'photos/'+s+'.jpg').concat('patch.svg')
   window.photos=await Promise.all(pictures.map(async url=>{const im=new Image();im.src=url;await im.decode();return im}))
   await document.fonts.ready
   window.requestAnimationFrame=()=>0
   window.shot=(id,ms)=>{
    if(ms===0){
      switch(id){
       case 'home':show('discover');break
       case 'ask':arrive('results');break
       case 'place':arrive('detail',$('.result'));break
       case 'sky':arrive('builder');break
       case 'tear':show('invite');tear();break
       case 'join':show('guest');$('.primary').animate([{backgroundSize:'0% 100%'},{backgroundSize:'100% 100%'}],{duration:600,fill:'both',delay:400});$('.primary').style.backgroundImage='linear-gradient(#54815c,#54815c)';$('.primary').style.backgroundRepeat='no-repeat';break
       case 'yes':$('.primary').getAnimations().forEach(a=>a.cancel());$('.primary').style.backgroundImage='none';commit($('.primary'));break
       case 'seat':show('cars');occupy();break
       case 'spin':show('passport');break
       default:arrive(id)
      }
      window.animated=document.getAnimations()
      for(const a of window.animated)a.pause()
    }
    for(const a of window.animated)a.currentTime=ms
    const t=ms/1000
    if(id==='home'&&ms>=400)$('input').value=request.slice(0,Math.floor((ms-400)*.05))
    if(id==='place'&&ms>=900)pull(55*Math.sin(Math.min(1,t-.9)*Math.PI*2))
    if(id==='sky'){
      const p=$('.builder')
      p.classList.toggle('scrubbing',ms>=400&&ms<4800)
      const a=Math.min(1,Math.max(0,(t-.95)/2.45)),back=Math.min(1,Math.max(0,(t-4)/.8))
      setSky(p,Math.round(300+420*a-274*back))
    }
    if(id==='ticket'||id==='live'||id==='film'){
      const v=Math.min(t/(id==='ticket'?2:1.2),1),c=$('canvas')
      if(id==='live'){c.dataset.angle=-.45+v*.55;$('.metrics strong').textContent=(94-Math.floor(10*v))+' ft'}
      drawTerrain(c,id==='live'?1:v*v*(3-2*v))
    }
    if(id==='spin')$('.badge').style.transform='perspective(500px) rotateY('+(-40+80*Math.min(t,1))+'deg) rotateZ(-7deg)'
   }
 })
 const enc=spawn('ffmpeg',['-v','error','-y','-f','image2pipe','-framerate','30','-vcodec','mjpeg','-i','-','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',path.join(out,'A-motion.mp4')],{stdio:['pipe','ignore','inherit']})
 const exit=once(enc,'close')
 try{
 for(const [id,count] of Object.entries({home:54,ask:42,place:75,sky:162,ticket:78,tear:39,join:30,yes:48,seat:42,vote:39,live:60,summit:60,spin:45,summary:45,film:66})){
   console.log(id)
   for(let frame=0;frame<count;frame++){
     await p.evaluate(([id,ms])=>window.shot(id,ms),[id,frame*1000/30])
     const jpg=await p.screenshot({type:'jpeg',quality:93})
     if(!enc.stdin.write(jpg))await once(enc.stdin,'drain')
   }
 }
 }finally{enc.stdin.end()}
 if((await exit)[0])throw Error('video encoding failed')
 }finally{await browser.close()}
}
record().catch(e=>{console.error(e);process.exitCode=1})
