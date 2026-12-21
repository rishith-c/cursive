// Local memory examples. All times, positions and records are illustrative.
document.body.classList.add('board')
const photos=['mist','walk','fog'],stops=[.16,.54,.86]
const pad=n=>String(n).padStart(2,'0')
const mmss=n=>Math.floor(n/60)+':'+pad(n%60)
// The detailed stitched perimeter aliases at 72 pt. Finish the small badge with a continuous binding.
const outline='M160 9C204 9 267 26 301 56L294 187Q285 271 160 318Q35 271 26 187L19 56C53 26 116 9 160 9Z'
const badge='<svg role="img" aria-label="East Peak patch" class="earned" width="72" height="74" viewBox="0 0 320 328"><image href="patch.svg" width="320" height="328"/><path d="'+outline+'" stroke="#123637" fill="none" stroke-width="15" stroke-linejoin="round"/><path d="'+outline+'" fill="none" stroke="#eec689" stroke-width="5"/></svg>'
glyphs.profile='M16 7a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM4 21a8 7 0 0 1 16 0Z'
const navigation='<nav aria-label="Main"><button data-next="discover">'+icon('compass')+'Discover</button><button data-next="plans">'+icon('calendar')+'Plans</button><button aria-current="page" data-next="history">'+icon('profile')+'You</button></nav>'
const statLine=(label,value)=>'<div class="metric"><span>'+label+'</span><b>'+value+'</b></div>'
const title=(name,sub,token='')=>'<div class="headline"><div><h1>'+name+'</h1><p>'+sub+'</p></div>'+token+'</div>'
const panel=(src,name,note)=>'<div class="sample">'+photo(src)+'<span><b>'+name+'</b><small>'+note+'</small></span></div>'
const thumbs=()=>'<div class="filmstrip">'+photos.map((img,i)=>'<button aria-label="Photo '+(i+1)+'">'+photo(img)+'</button>').join('')+'</div>'
const bottom=(text,action)=>'<footer><button class="filled" data-next="'+action+'">'+text+'</button></footer>'
const splitRow='<div class="splits">'+statLine('Mile 1','24:10')+statLine('Last 0.94 mi','24:20')+'</div>'
const profile=elevationView()+'<div class="readingTime"></div>'
const count='<p class="summaryline">1.94 mi · 48:30 moving · 932 ft climbed</p>'
function finished(n){
 const top=title('East Peak','Tuesday, Jan 5 · Hike',badge)
 const replay=routeView()
 const rows=[
  replay+top+count+profile+thumbs()+splitRow,
  top+'<div class="total">48:30</div><p>Moving time · 1.94 mi · 932 ft climbed</p>'+splitRow+profile+replay+thumbs(),
  '<div class="picture">'+panel('fog','East Peak','Tuesday, Jan 5 · Hike')+badge+'</div>'+thumbs()+count+replay+profile+splitRow
 ]
 return '<div class="page">'+rows[n-1]+'</div>'+bottom('View history','history')
}
const totals=[['8.12','3 outings · 2,106 ft climbed'],['32.46','12 outings · 7,305 ft climbed'],['284.70','96 outings · 54,126 ft climbed']]
const spanPicker='<div class="period">'+['Week','Month','Year'].map((t,i)=>'<button aria-pressed="'+(!i)+'">'+t+'</button>').join('')+'</div>'
const places=[
 ['East Peak','1.94 mi · 48:30','Jan 5','fog'],
 ['South Rodeo Beach','3.06 mi · 27:42','Jan 4','coast'],
 ['Mount Davidson','3.12 mi · 52:16','Jan 3','hills'],
 ['Morning walk','32:18 · No GPS','Dec 31','grove'],
 ['East Peak','1.94 mi · 50:15','Dec 19','sun'],
 ['East Peak','1.94 mi · 55:02','Nov 29','gold']
]
function entries(withImage){
 return places.map(([place,note,day,pic],i)=>'<button class="entry" data-id="'+i+'">'+(withImage?photo(pic):'')+'<span><b>'+place+'</b><small>'+note+'</small></span><small>'+day+'</small></button>').join('')
}
const stats='<div class="rollup"></div>'
const visits='<button class="visits" data-next="visits"><span><b>East Peak</b><small>You’ve been here 3 times</small></span>Compare '+icon('next',16)+'</button>'
const record='<div class="record">'+icon('flag',18)+'<span>Fastest East Peak hike · 48:30</span></div>'
function historyPage(n){
 const views=[
  routeView()+visits+spanPicker+stats+record+'<h2>All outings</h2>'+entries(true),
  spanPicker+stats+'<h2>Personal records</h2>'+statLine('Longest outing','8.4 mi')+statLine('Biggest climb','1,484 ft')+visits+'<h2>All outings</h2>'+entries(false),
  spanPicker+stats+'<div class="gallery">'+photos.map((img,i)=>'<button data-next="visits" aria-label="East Peak visit '+(i+1)+'">'+photo(img)+'</button>').join('')+'</div>'+visits+record+'<h2>All outings</h2>'+entries(true)
 ]
 return '<div class="page scroller"><h1>History</h1>'+views[n-1]+'</div>'+navigation
}
function comparisons(){
 return '<div class="page">'+title('East Peak','You’ve been here 3 times',badge)+routeView()+
 '<h2>Same route · 1.94 mi</h2>'+statLine('Jan 5 · Personal best','48:30')+statLine('Dec 19','50:15')+statLine('Nov 29','55:02')+'<p class="explain">You finished 6 min 32 sec faster than on your first visit.</p></div>'+bottom('Back to history','history')
}
function empty(n){
 const intro='<h1>History</h1>'
 const messages=[
  '<div class="example">'+routeView()+'</div><h2>Your first route</h2><p>Finish a hike or run to see the ground you covered and replay each climb.</p>',
  '<div class="blank"><h1>No outings yet</h1><p>Finish a walk, hike or run to start your weekly totals and personal records.</p></div>',
  '<div class="postcards">'+photo('hills')+photo('fog')+'</div><h2>Remember your first sunrise</h2><p>Your photos, route and time stay together when you finish an outing.</p>'
 ]
 return '<div class="page">'+intro+messages[n-1]+'</div>'+bottom('Find a place','discover')
}
function noGPS(n){
 const head=title('Morning walk','Thursday, Dec 31 · 8:14 AM')
 const note='<div class="missing"><h2>No GPS signal</h2><p>Your time is saved. Route, distance and pace need a GPS track.</p></div>'
 const duration='<div class="total">32:18</div><p>Elapsed time</p>'
 const clock=statLine('Started','8:14 AM')+statLine('Finished','8:46 AM')
 const photoRow=panel('grove','Forest path','Photo at 8:27 AM')
 const views=[
  head+photoRow+statLine('Elapsed time','32:18')+note+clock,
  head+duration+clock+note,
  '<div class="large">'+panel('grove','Morning walk','Thursday, Dec 31 · 8:14 AM')+'</div>'+statLine('Elapsed time','32:18')+note
 ]
 return '<div class="page">'+views[n-1]+'</div>'+bottom('View history','history')
}
const templates={finished,history:historyPage,visits:comparisons,empty,noGPS,
 plans:()=>'<div class="page"><h1>Plans</h1>'+panel('fog','East Peak','Tuesday at 7:22 AM · Sunrise')+'</div>'+navigation,
 discover:()=>'<div class="page"><h1>Discover</h1>'+panel('fog','East Peak','Sunrise · Mount Tamalpais')+'</div>'+navigation}
async function display(a,n,key){
 a.className='memory m'+n+' '+key+'Page'
 a.innerHTML=status('8:52')+templates[key](n)
 const get=s=>a.querySelector(s)
 const frost=Array.from(a.querySelectorAll('.sample img'),img=>frostCard(img))
 if(key==='finished'){
   let selected=-1
   const reel=Array.from(a.querySelectorAll('.filmstrip button'))
   const jump=follow(a,n,1,t=>{
     const time=386+Math.round(48.5*t)
     const when=Math.floor(time/60)+':'+pad(time%60)+' AM'
     get('.readingTime').textContent=when+' · '+feet(t).toLocaleString('en-US')+' ft · '+mmss(Math.round(1500-104*Math.sin(t*9)))+' /mi'
     const closest=stops.reduce((best,k,i)=>Math.abs(t-k)<Math.abs(t-stops[best])?i:best,0)
     if(closest!==selected){
       selected=closest
       reel.forEach((b,j)=>b.setAttribute('aria-pressed',j===closest))
       const image=get('.picture .sample')
       if(image&&image.querySelector('canvas')){
         const next=new Image()
         next.src='photos/'+photos[closest]+'.jpg'
         image.prepend(next)
         frostCard(next).then(()=>{if(next.isConnected)return;image.querySelectorAll('canvas').forEach((c,i)=>{if(i)c.remove()})})
       }
     }
     get('.relief').querySelectorAll('svg>circle[r="5"]').forEach((dot,j)=>{
       if(j>=photos.length)return
       let pin=get('.pinPhoto.p'+j)
       if(!pin){
         pin=document.createElement('img');pin.alt='';pin.src='photos/'+photos[j]+'.jpg'
         pin.className='pinPhoto p'+j;get('.relief').append(pin)
       }
       const u=Number(dot.getAttribute('cx')),v=Number(dot.getAttribute('cy'))
       const near=Math.abs(stops[j]-t)<.12
       const direction=j===2?-1:1
       const dx=near?direction*36:0
       pin.style.left=(u+dx)+'px';pin.style.top=v+'px'
       if(dx){
         const link=document.createElementNS('http://www.w3.org/2000/svg','path')
         link.setAttribute('d','M'+u+' '+v+'l'+dx+' -21')
         link.setAttribute('stroke','white');link.setAttribute('stroke-width',1.4)
         dot.before(link)
       }
     })
   },stops)
   reel.forEach((b,i)=>b.onclick=()=>jump(stops[i]))
   jump(n===3?.86:.68)
 }else if(get('.relief')){
   if(key==='empty'){
    relief(get('canvas'),1)
    get('.relief').removeAttribute('role');get('.relief').removeAttribute('tabindex')
   }else follow(a,1,1,()=>{})
 }
 if(key==='history'){
   const switches=Array.from(a.querySelectorAll('.period button'))
   function period(i){
     switches.forEach((button,j)=>button.setAttribute('aria-pressed',i===j))
     get('.rollup').innerHTML='<div class="total">'+totals[i][0]+' mi</div><p>'+totals[i][1]+'</p>'
   }
   switches.forEach((b,i)=>b.onclick=()=>period(i));period(0)
   for(const b of a.querySelectorAll('.entry'))b.onclick=()=>{
     const index=Number(b.dataset.id)
     if(index===0||index===3||index>3)return display(a,n,index===0?'finished':index===3?'noGPS':'visits')
     const [name,note,day,img]=places[index]
     a.innerHTML=status('8:52')+'<div class="page">'+title(name,day)+panel(img,name,note)+'</div>'+bottom('Back to history','history')
     frostCard(get('.sample img'))
     get('footer button').onclick=()=>display(a,n,'history')
   }
 }
 for(const b of a.querySelectorAll('[data-next]'))b.onclick=()=>display(a,n,b.dataset.next)
 await Promise.all(frost)
}
window.ready=(async()=>{
 await trailLight.ready
 for(const [key,label] of Object.entries({finished:'Finished',history:'History',empty:'Empty',noGPS:'No GPS'}))for(const n of [1,2,3]){
  const frame=document.createElement('figure')
  frame.innerHTML='<figcaption>'+n+' · '+label+'</figcaption><article></article>'
  main.append(frame);await display(frame.querySelector('article'),n,key)
 }
 await Promise.all(Array.from(document.images,img=>img.decode().catch(()=>{throw Error('Image '+img.src)})))
})()
window.checkReview=()=>{
 for(const a of document.querySelectorAll('article')){
   const page=a.querySelector('.page')
   if(!page.matches('.scroller')&&page.scrollHeight>page.clientHeight+1)throw Error('Memory overflow '+a.className+' '+(page.scrollHeight-page.clientHeight))
   if(a.matches('.noGPSPage')&&a.querySelector('.relief'))throw Error('Unexpected GPS')
   if(a.matches('.historyPage')){
     if(a.querySelector('footer')||!a.querySelector('nav [aria-current]'))throw Error('History navigation')
     if(a.querySelector('canvas')){
       const pixel=a.querySelector('canvas').getContext('2d').getImageData(80,80,1,1).data
       if(!pixel[3])throw Error('Missing history relief')
     }
     a.querySelector('.period button:last-child').click()
     if(!a.innerText.includes('284.70'))throw Error('Range selection')
     a.querySelector('.visits').click()
     if(!a.textContent.includes('55:02'))throw Error('Visit comparison')
   }
 }
}
