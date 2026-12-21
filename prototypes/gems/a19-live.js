// Interaction study. Workout values are fixtures and no sensor or store is accessed.
document.body.classList.add('board')
const metric=(label,value)=>'<div class="metric"><span>'+label+'</span><b>'+value+'</b></div>'
const timecode=t=>Math.floor(t/60)+':'+String(Math.floor(t%60)).padStart(2,'0')
const readout=(value,unit)=>'<div class="reading">'+value+'<em>'+unit+'</em></div>'
const focusPhoto=(title,caption)=>'<div class="sample">'+photo('fog')+'<span><b>'+title+'</b><small>'+caption+'</small></span></div>'

const demos=[]
async function workout(kind,style){
 const run=kind==='Run',a=document.createElement('article')
 const total=run?3.16:1.94,endPoint=1-.12/total
 let paused=kind==='Paused',moving=run?1520:2730,elapsed=moving+(run?24:62),dist=run?3.04:1.82,seek=endPoint
 const sport=run?'Run':'Hike'
 const f=document.createElement('figure')
 f.innerHTML='<figcaption>'+style+' · '+kind+'</figcaption>'
 a.className=['','one','two','three'][style]
 f.append(a);main.append(f)
 const header='<header><h1></h1><span>'+icon('location',16)+'GPS strong</span></header>'
 const body=style===1?routeView()+'<div class="location">East Peak</div><div class="timing"></div><div class="readout"></div><div class="metrics"></div>':
   style===2?'<div class="readout"></div><div class="metrics"></div>'+routeView()+'<div class="location"></div><div class="timing"></div>':
   focusPhoto('East Peak','Sunrise in 14 min · 7:26 AM')+'<div class="readout"></div><div class="timing"></div>'+routeView()+'<div class="height"></div>'+elevationView()
 a.innerHTML=status('7:12')+'<div class="work">'+header+body+
  '<button class="details">Splits and details'+icon('next',18)+'</button></div>'+
  '<footer class="controls"><button class="pause filled"></button><button class="finish" aria-label="Hold to finish workout">'+icon('flag',19)+'Hold to finish</button></footer>'
 const el=s=>a.querySelector(s)
 if(style===3)await frostCard(el('.sample img'))
 const pause=el('.pause'),finish=el('.finish')
 function data(){
   const back=endPoint-seek,delta=back*total,distance=(dist-delta).toFixed(2)
   const seconds=Math.round(moving*seek/endPoint),pace=run?518:1560
   return {distance,seconds,now:timecode(pace+Math.round(30*Math.sin(back*15))),average:timecode(Math.round(moving/dist)),remaining:(.12+delta).toFixed(2),minutes:Math.round((.12+delta)*(run?18:42)),height:feet(seek).toLocaleString('en-US'),climb:Math.round((run?724:892)*seek/endPoint)}
 }
 function paint(){
   const d=data(),past=seek<endPoint,back=endPoint-seek
   const earlier=432-Math.round((moving-d.seconds)/60)
   const when=Math.floor(earlier/60)+':'+String(earlier%60).padStart(2,'0')+' AM'
   a.classList.toggle('paused',paused)
   a.classList.toggle('past',past)
   el('h1').textContent=past?'Earlier · '+when:'East Peak '+sport.toLowerCase()
   el('header span').innerHTML=past?'Back to live':paused?icon('pause',17)+'Paused':icon('location',16)+'GPS strong'
   pause.innerHTML=icon(paused?'play':'pause')+(paused?'Resume':'Pause')
   const left=d.remaining+' mi to the top · '+d.minutes+' min'
   const clock=past?d.height+' ft · '+d.now+' /mi':paused?(style===1?'Paused at 7:12 AM':'Moving time · '+timecode(d.seconds)):'Sunrise in 14 min'
   const extra=paused?metric('Elapsed',timecode(elapsed)):run?metric('Heart rate','152 bpm'):metric('Climb',d.climb+' ft')
   const underway=metric('Moving time',timecode(d.seconds))
   const mileage=metric('Distance',d.distance+' mi')
   if(style===1){
    el('.location').textContent=past?'At this point':left
    el('.timing').innerHTML=(past?'':icon(paused?'pause':'sun',20))+clock
    el('.readout').innerHTML=paused?readout(timecode(d.seconds),'moving'):run?readout(d.now,'/mi now'):readout(d.distance,'mi walked')
    el('.metrics').innerHTML=(paused?'':run?mileage:underway)+extra
   }else if(style===2){
    el('.readout').innerHTML=readout(paused?'Paused':run?d.now:timecode(d.seconds),'')+'<p class="note">'+(paused?'Stopped at 7:12 AM':run?'Current pace per mile':'Moving time')+'</p>'+
       '<div class="bigpair"><div>'+d.distance+' <small>Miles</small></div><div>'+(run?d.average:d.climb)+'<small>'+(run?'Avg pace /mi':'Feet climbed')+'</small></div></div>'
    el('.metrics').innerHTML=run?underway:metric('Average pace',d.average+' /mi')
    el('.location').textContent=left
    el('.timing').innerHTML=(past?'':icon(paused?'pause':'sun',20))+clock
   }else{
    el('.sample b').textContent=paused?'Paused at 7:12 AM':past?'East Peak · '+when:'East Peak'
    el('.sample small').textContent=left
    el('.readout').innerHTML=paused?readout(timecode(d.seconds),'moving'):readout(String(14+432-earlier),'min to sunrise')
    el('.sample canvas').style.filter='brightness('+(1-.11*back)+') saturate('+(1-.54*back)+')'
    el('.relief canvas').style.filter=past?'brightness(.84) saturate(.74)':''
    el('.timing').textContent=d.distance+' mi · '+(past||run?d.now+' /mi':timecode(d.seconds)+' moving')
    el('.height').innerHTML='<b>'+d.height+' ft elevation</b><span>'+d.climb+' ft climbed</span>'
   }
 }
 const select=follow(a,style,endPoint,t=>{seek=t;paint()})
 if(kind==='Scrubbing')select(.42)
 el('header span').onclick=()=>select(endPoint)
 pause.onclick=()=>{paused=!paused;select(endPoint)}
 el('.details').onclick=()=>{
  const d=data(),drawer=document.createElement('div')
  drawer.className='drawer'
  drawer.innerHTML='<header><h2>'+sport+' details</h2><button class="close">Done</button></header>'+
   metric('Elapsed',timecode(elapsed))+metric('Moving',timecode(d.seconds))+metric('Distance',d.distance+' mi')+metric('Current pace',d.now+' /mi')+metric('Average pace',d.average+' /mi')+metric('Climb',d.climb+' ft')+metric('Elevation',d.height+' ft')+(run?metric('Heart rate · Watch','152 bpm'):'')+metric('East Peak',d.remaining+' mi · '+d.minutes+' min')+
   '<h2>Splits</h2>'+(run?metric('Mile 1','8:12')+metric('Mile 2','8:24')+metric('Mile 3','8:24'):metric('Mile 1','24:10')+metric('Last 0.82 mi','21:20'))
  a.append(drawer)
  drawer.querySelector('button').onclick=()=>drawer.remove()
 }
 let hold
 function cancel(){clearTimeout(hold);finish.classList.remove('pressing')}
 function commit(){
   cancel()
   a.innerHTML=status('7:12')+'<div class="finished"><h1>'+sport+' complete</h1><p>East Peak · '+dist.toFixed(2)+' mi</p>'+'<img alt="East Peak patch" src="patch.svg">'+metric('Moving time',timecode(moving))+metric('Climb',(run?724:892)+' ft')+'</div>'
 }
 finish.onpointerdown=e=>{
   if(e.button!==0)return
   finish.classList.add('pressing');hold=setTimeout(commit,600)
 }
 finish.onpointerup=finish.onpointerleave=finish.onpointercancel=cancel
 finish.onclick=e=>{if(e.detail===0){if(finish.dataset.confirm)commit();else{finish.dataset.confirm='1';finish.textContent='Confirm finish'}}}
 demos.push({a,select})
}
window.ready=(async()=>{
 await trailLight.ready
 for(const kind of ['Hike','Run','Paused','Scrubbing'])for(const n of [1,2,3])await workout(kind,n)
})()
window.checkReview=()=>{
 for(const {a,select} of demos){
  const button=a.querySelector('.pause'),before=button.textContent
  if(a.querySelector('.work').scrollHeight>a.querySelector('.work').clientHeight+1)throw Error('Workout overflow '+a.className)
  select(.3)
  if(!a.querySelector('h1').textContent.includes('Earlier'))throw Error('Scrub')
  button.click()
  if(button.textContent===before)throw Error('Pause')
  button.click()
 }
}
