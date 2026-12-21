// Interactive East Peak path. Local examples only.
const query='A peak above the clouds for my Insta'
const weekdays=['Friday','Saturday','Sunday']
const forecast=[
 {rating:'Poor',window:null},
 {rating:'Good',window:[417,490]},
 {rating:'Poor',window:null}
]
const people=['Maya Chen','Eli Torres','Nora Davis','Max Keller','Ada Park','Leo Ortiz']
const candidates=[
 ['walk','Mount Tamalpais','Good','East Peak may clear the fog.'],
 ['bridge','Marin Headlands','Fair','The bridge may clear the fog.'],
 ['hills','Marin hills','Poor','Fog may hide the ridges.']
]
const state={day:1,time:446,alert:false,query,guests:new Set([0,1]),saved:false}
const fmt=m=>daylight.clock(m).slice(0,-3)
const el=(root,sel)=>root.querySelector(sel)
const face=i=>photo('person'+i,'face')
const attending=[5,4]
const avatarStack=()=>'<div class="stack">'+attending.map(face).join('')+'</div>'
const heroPhoto=(pic,label,caption)=>`<div class="hero">${photo(pic)}<div class="copy"><h1>${label}</h1><p>${caption}</p></div></div>`
const footer=(left,quiet,right,filled)=>`<footer>${btn(left,quiet,'quiet')}${btn(right,filled,'filled')}</footer>`
const back=to=>btn(to,icon('back'),'symbol','Back')
const choices=['Above the clouds','A quiet beach','Sunset views']
const planDay=()=>weekdays[state.day]+', Jan '+(state.day+1)
const selectedPlace='East Peak &nbsp;·&nbsp; Mount Tamalpais'
const feed=[
 ['gold','Mount Tamalpais','Peak · 16 mi','Good chance of a sunrise above the fog.'],
 ['trail','Marin Headlands','Coast · 9 mi','Stairs lead to a coastal overlook.'],
 ['grove','Mount Tam woods','Forest · 15 mi','A road winds through the trees.'],
 ['coast','Marin coast','Coast · 12 mi','Cliffs above a sheltered cove.']
]
const screens={
 discover:()=>`
   <div class="hero">${photo('forest')}</div>
   <div class="city">${icon('location',16)} San Francisco</div>
   <form>${icon('search',20)}<input aria-label="What do you want to see?" placeholder="What do you want to see?">${btn('dictate',icon('mic'),'symbol','Try a spoken request')}</form>
   <div class="examples">${choices.map(s=>btn('example',s,'chip')).join('')}</div>
   <div class="feed">
     <div class="friends">${people.slice(0,5).map((name,i)=>btn('friend',face(i)+name.split(' ')[0],'person')).join('')}</div>
     <header><h2>Today’s gem</h2>${btn('filter',icon('tune',18)+'Filters','quiet')}</header>
     <div class="places">${feed.map(([p,n,meta,why],i)=>btn(i?'local':'place',photo(p)+`<span><small>${meta}</small><strong>${n}</strong>${why}</span>`,'destination')).join('')}</div>
   </div>
   <nav>${[['compass','Discover'],['map','Map'],['calendar','Plans'],['people','You']].map(([g,n],i)=>btn(['discover','map','ticket','profile'][i],icon(g)+n,'tab')).join('')}</nav>`,
 results:()=>`
   ${heroPhoto('ridge',query,'Near San Francisco · Saturday morning')}${back('discover')}
   <section>${candidates.map(([p,n,chance,why],i)=>btn(i?'local':'place',photo(p)+`<span><b>${n}</b><small>${why}</small><em>${icon('cloud',17)}${chance} chance</em></span>`,'result')).join('')}</section>
   ${footer('filter','Filters','place','Open top pick')}`,
 place:()=>`
   ${heroPhoto('walk','Mount Tamalpais','East Peak · Marin County, CA')}${back('results')}
   ${btn('report',icon('flag'),'symbol report','Report a problem')}
   ${btn('save',icon('save'),'symbol save','Save Mount Tamalpais')}
   <section><header><h2>Above the bay</h2>${avatarStack()}</header>
   <p>On a clear day you can see all the way to Mount Diablo from the lookout.</p>
   ${row('peak','Plank Walk Trail','0.3 mi up · Moderate · Rocky near the top')}
   ${row('car','16 mi away · Paid parking','East Peak lot · Park opens at 7 AM')}
   <div class="credits"><span>${icon('cloud',17)}Good chance above fog</span>Photo by Kevin Wolf</div></section>
   ${footer('directions',icon('location',18)+'Directions','sky','Plan it')}`,
 sky:()=>`
   <div class="hero">${photo('fog')}<div class="copy"><h1>7:26 AM</h1><p></p></div></div>
   <div class="summit">${selectedPlace}</div>
   <section>
    <div class="days">${weekdays.map((d,i)=>btn('day',d.slice(0,3)+'<small>'+forecast[i].rating+'</small>','chip',d+', '+forecast[i].rating)).join('')}</div>
    <div class="skyband" role="slider" tabindex="0" aria-label="Forecast time"></div>
    <div class="scale"></div>
    <div class="window"><i></i><span></span></div>
    <label>Alert me if the sky changes<input type="checkbox" switch role="switch"></label>
   </section>
   ${footer('place','Back','ticket','Use this time')}`,
 ticket:()=>`
   ${heroPhoto('mist','East Peak','Saturday, Jan 2 · Sunrise at 7:26 AM')}${back('sky')}
   ${btn('chat',icon('chat'),'symbol chat','Plan chat')}
   <section>
    <div class="paper">
     ${btn('fly',terrain(156)+'<span>'+icon('play',16)+'Fly the route</span>','flight')}
     <div class="itinerary">${[['6:15','Leave San Francisco','50 min drive to East Peak parking'],['7:05','Walk up Plank Walk','0.3 mi · 200 ft climb · Rocky'],['7:20','Set up by the lookout','Face east for sunrise at 7:26 AM'],['8:00','Back at the car','Coffee in Mill Valley']].map(([t,title,note])=>`<div><time>${t}</time><span><b>${title}</b><small>${note}</small></span></div>`).join('')}</div>
     <div class="stub"><div>${avatarStack()}<span><b>${attending.length} going</b><small>Scan to join</small></span></div><img src="demo-invite.svg" alt="QR code for the sample invitation"></div>
    </div>
    <div class="weather">${icon('cloud',18)}<span>Cool and breezy · Bring layers and water</span></div>
   </section>
   ${footer('calendar','Add to Calendar','invite','Invite friends')}`,
 invite:()=>`
   ${heroPhoto('rock','Who’s in?','East Peak · '+planDay())}${back('ticket')}
   <section><header><h2>Friends</h2><small class="count"></small></header>
   <div class="list">${btn('crew','<div class="stack">'+[0,1,2].map(face).join('')+'</div>Sunrise crew<span>'+icon('check',20)+'</span>','guest crew')}${people.slice(0,4).map((n,i)=>btn('person',face(i)+n+'<span>'+icon('check',20)+'</span>','guest')).join('')}</div>
   </section>
   ${footer('link',icon('share',18)+'Copy link','send','Send in Messages')}`
}
function holdToPlan(p){
 const use=el(p,'.filled')
 use.setAttribute('aria-description','Hold to make this plan')
 let timer
 use.onpointerdown=e=>{
   if(e.button!==0||use.disabled)return
   use.classList.add('holding')
   timer=setTimeout(()=>{if(p.isConnected)show('ticket')},600)
 }
 use.onpointercancel=use.onpointerleave=use.onpointerup=()=>{
   clearTimeout(timer)
   use.classList.remove('holding')
 }
}
function mount(id,skyState){
 const p=document.createElement('article')
 p.className=id
 p.innerHTML=status('9:41')+screens[id]()
 main.append(p)
 if(id==='ticket'){
   p.dataset.skin='Navy'
   el(p,'canvas').dataset.hour=state.time/60
   drawTerrain(el(p,'canvas'))
   const day=planDay()
   el(p,'.copy p').textContent=day+' · '+(state.time===daylight.rise?'Sunrise at ':state.time===daylight.set?'Sunset at ':'')+daylight.clock(state.time)
   if(state.time!==446){
     const start=state.time-21
     const times=[start-50,start,start+15,start+55]
     p.querySelectorAll('time').forEach((t,i)=>t.textContent=fmt(times[i]))
     el(p,'.itinerary>div:nth-child(3) small').textContent='At the lookout by '+daylight.clock(state.time)
     el(p,'.itinerary>div:last-child small').textContent='Return to East Peak lot'
   }
 }
 if(id==='results')el(p,'h1').textContent=state.query
 if(id==='place')el(p,'.save').setAttribute('aria-pressed',state.saved)
 if(id==='invite')paintGuests(p)
 mountA7(p,id,skyState)
 return p
}
function paintGuests(p){
 el(p,'.count').textContent=state.guests.size+' selected'
 el(p,'.crew').setAttribute('aria-pressed',[0,1,2].every(i=>state.guests.has(i)))
 p.querySelectorAll('[data-do=person]').forEach((b,i)=>b.setAttribute('aria-pressed',state.guests.has(i)))
 el(p,'.filled').disabled=!state.guests.size
}
function show(id){
 if(board)return
 main.replaceChildren()
 const route={swipe:'matches',floating:'matches'}[id]||id
 mount(Object.hasOwn(screens,route)?route:'discover')
}
function notifyUser(text){
 const box=document.querySelector('#notice')
 box.textContent=text
 clearTimeout(notifyUser.timer);notifyUser.timer=setTimeout(()=>box.textContent='',2200)
}
if(!('switch' in document.createElement('input')))document.documentElement.classList.add('fallback')
document.addEventListener('DOMContentLoaded',()=>startA7())
window.onhashchange=()=>show(location.hash.slice(1))
main.onsubmit=e=>{e.preventDefault();state.query=e.target.querySelector('input').value.trim()||query;show('results')}
main.onclick=async e=>{
 const b=e.target.closest('button')
 if(!b)return
 const p=b.closest('article'),a=b.dataset.do
 if(typeof handleA7==='function'&&handleA7(p,b,a))return
 if(p.matches('.sky')&&a==='ticket'&&e.detail){
   notifyUser('Hold “Use this time” to make a plan.')
   return
 }
 if(a==='join'){
   if(!attending.includes(0))attending.splice(0,attending.length,0,1,5)
   return show('ticket')
 }
 if(Object.hasOwn(screens,a))return show(a)
 if(a==='example'||a==='dictate'){state.query=a==='example'?b.textContent:query;show('results');return}
 if(a==='save'){state.saved=!state.saved;b.setAttribute('aria-pressed',state.saved);return}
 if(a==='crew'||a==='person'){
  if(a==='crew'){
    const on=b.getAttribute('aria-pressed')==='true'
    for(const i of [0,1,2])on?state.guests.delete(i):state.guests.add(i)
  }
  else{
    const i=Array.from(p.querySelectorAll('[data-do=person]')).indexOf(b)
    if(state.guests.has(i))state.guests.delete(i);else state.guests.add(i)
  }
  paintGuests(p);return
 }
 if(a==='send')return notifyUser('Preview · No invites sent.')
 if(a==='link'){
  try{await navigator.clipboard.writeText(sampleInviteURI);notifyUser('Preview link copied')}
  catch{notifyUser('Preview link unavailable')}
  return
 }
 if(a==='fly'){
   const c=el(b,'canvas')
   if(matchMedia('(prefers-reduced-motion: reduce)').matches)return
   const start=performance.now()
   function step(now){
    if(!c.isConnected)return
    const t=Math.min(1,(now-start)/1600)
    drawTerrain(c,t*t*(3-2*t));if(t<1)requestAnimationFrame(step)
   }
   requestAnimationFrame(step);return
 }
 if(a==='report')return notifyUser('Preview · No report sent.')
 if(a==='chat')return notifyUser('Plan chat · East Peak · '+attending.length+' going')
 notifyUser('Preview limited to the East Peak plan.')
}
