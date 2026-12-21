// Comparison at 1 CSS px per point. Each column shares a single simulated workout.
document.body.classList.add('board')
const activityStates=['Hike','Run','Paused','Arrived']
const marks={
 1:'M1 19 9 5l5 9 3-5 6 10H1ZM6 11l3 2 3-2',
 2:'M3 18c1-6 14 0 14-5S6 13 6 8s9-2 14-5M5 19a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
 3:'M2 17h20M6 20h12M6 17a6 6 0 0 1 12 0M12 3v4M2 8l3 3M22 8l-3 3',
 Paused:'M8 5v14M16 5v14',
 Arrived:'M5 21V4q4-2 7 0t8 0v10q-4 2-8 0t-7 0'
}
function emblem(key){
 return '<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="'+(key==='Paused'?4:2.1)+'" stroke-linecap="round" stroke-linejoin="round"><path d="'+marks[key]+'"/></svg>'
}
function approach(style,last){
 if(style===1)return '<div class="land"><canvas></canvas><svg aria-hidden="true"></svg></div>'
 if(style===3)return '<img class="firstLight" alt="" src="photos/fog.jpg">'
 // Plan view of the same approach in the map coordinate system.
 const path=track.map(({x,y})=>[(x-34)*6+9,(y-94)*2.3+12])
 return '<svg class="trace" viewBox="0 0 348 40" aria-hidden="true">'+line(path,last,false)+'</svg>'
}
function line(path,last,land){
 const segment=i=>path.slice(0,i+1).map(p=>p.join(',')).join(' ')
 const [x,y]=path[last],ink=land?'#142b48':'black'
 return '<g stroke-linecap="round" stroke-linejoin="round" fill="none"><polyline points="'+segment(160)+'" stroke="'+ink+'" stroke-width="5"/>'+
 '<polyline points="'+segment(160)+'" stroke="white" stroke-width="2.5" stroke-dasharray="1 4"/>'+
 '<polyline points="'+segment(last)+'" stroke="#ff914e" stroke-width="3"/></g>'+
 '<circle cx="'+x+'" cy="'+y+'" r="5" stroke="'+ink+'" stroke-width="2" fill="white"/>'
}
function lockScreen(widget){
 const torch='<path d="M6 2h12v3H6zm0 6h12l-3 5v8H9v-8z" fill="currentColor"/>'
 const camera='<path fill-rule="evenodd" d="M4 6h3l2-3h6l2 3h3q2 0 2 2v10q0 2-2 2H4q-2 0-2-2V8q0-2 2-2m8 2a5 5 0 1 0 0 10 5 5 0 1 0 0-10m0 2a3 3 0 1 0 0 6 3 3 0 1 0 0-6" fill="currentColor"/>'
 const quick=path=>'<span><svg width="24" height="24" viewBox="0 0 24 24">'+path+'</svg></span>'
 return '<article>'+status('')+'<div class="sensor"></div><div class="date">Saturday, January 16</div><div class="clock">7:12</div>'+widget+'<div class="quick">'+quick(torch)+quick(camera)+'</div></article>'
}
function paintActivity(f,style,kind){
 const run=f.dataset.sport==='Run',paused=kind==='Paused',arrived=f.dataset.sport==='Arrived'
 const miles=run?'3.04':arrived?'1.94':'1.82',time=run?'25:20':arrived?'48:30':'45:30'
 const last=arrived?160:Math.round(160*(1-.12/(run?3.16:1.94)))
 const state=paused||arrived?kind:style
 const [number,unit,detail,compact]=[
   [miles,'mi',time+' moving',miles+' mi'],
   [time,'',miles+' mi  ·  '+(run?'8:38 /mi':'25:00 /mi'),time],
   [arrived?'11':'14','min',arrived?'At East Peak':paused?time+' moving':'0.12 mi to peak',arrived?'11m':'14m']
 ][style-1]
 const label=style===3?'Sunrise in':'East Peak'
 const action=paused?'Resume':'Pause'
 const control=arrived?'':'<button aria-label="'+action+'" title="'+action+'">'+(paused?'<svg width="24" height="24" viewBox="0 0 24 24"><path d="M6 4Q6 2 8 3L21 11Q23 12 21 13L8 21Q6 22 6 20Z" fill="currentColor"/></svg>':emblem('Paused'))+'</button>'
 const large=expanded=>'<div class="'+(expanded?'expanded':'lock')+'">'+approach(style,last)+
   '<div class="topline"><span>'+emblem(state)+label+'</span><span>'+kind+'</span></div>'+
   '<div class="big">'+number+'<span>'+unit+'</span></div><div class="sub">'+detail+'</div>'+control+'</div>'
 f.className='way'+style+(paused?' muted':'')
 f.innerHTML='<figcaption>'+style+' · '+kind+'</figcaption>'+(f.dataset.context?lockScreen(large(false)):large(false))+
  '<div class="islands"><div class="compact"><span>'+emblem(state)+'</span><span>'+compact+'</span></div><div class="minimal">'+emblem(state)+'</div></div>'+large(true)
 for(const canvas of f.querySelectorAll('canvas')){
   const path=relief(canvas,1)
   canvas.nextElementSibling.innerHTML=line(path,last,true)
 }
 for(const b of f.querySelectorAll('button'))b.onclick=()=>paintActivity(f,style,paused?f.dataset.sport:'Paused')
}
window.ready=trailLight.ready.then(async()=>{
 for(const kind of activityStates)for(let style=1;style<=3;style++){
   const f=document.createElement('figure')
   if(kind==='Hike')f.dataset.context='lock'
   f.dataset.sport=kind==='Paused'?'Hike':kind
   main.append(f)
   paintActivity(f,style,kind)
 }
 await Promise.all([...document.images].map(i=>i.decode()))
})
window.checkReview=()=>{
 for(const f of main.querySelectorAll('figure')){
   for(const [sel,w,h] of [['.lock',371,160],['.compact span',52.33,36.67],['.minimal',36.67,36.67],['.expanded',371,152]]){
     const box=f.querySelector(sel).getBoundingClientRect()
     if(Math.abs(box.width-w)>.02||Math.abs(box.height-h)>.02)throw Error(sel+' size')
   }
   const arrived=f.dataset.sport==='Arrived'
   if(f.querySelectorAll('button').length!==(arrived?0:2)||f.querySelector('.islands button'))throw Error('Unexpected control')
   if(arrived)continue
   const before=f.querySelector('.big').textContent,action=f.querySelector('button').title
   f.querySelector('button').click()
   if(f.querySelector('.expanded button').title===action||f.querySelector('.big').textContent!==before)throw Error('Pause mismatch')
   f.querySelector('.expanded button').click()
   if(f.querySelector('.big').textContent!==before)throw Error('Resume changed the fixture')
 }
}
