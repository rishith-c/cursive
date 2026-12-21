// Three treatments of the same local forecast fixture. No permission requests.
if(!('switch' in document.createElement('input')))document.documentElement.classList.add('fallback')
styles.Ink=['#304041','#7b8179','#f6f5ef','#c7d5dd','#ffffff']
const dayNames=['Fri','Sat','Sun'],full=['Friday','Saturday','Sunday']
const windows=[[436,462],[410,490],null]
const status=`<aside>9:41<svg width="78" height="14" viewBox="0 0 78 14" fill="currentColor"><path d="M1 12V9h3v3zm5 0V7h3v5zm5 0V4h3v8zm5 0V2h3v10z" stroke="currentColor" stroke-linejoin="round"/><path d="M25 5q8-8 17 0l-2 2q-6.5-6-13 0zm3 3q5.5-5 11 0l-2 2q-3.5-3-7 0zm3 3q2.5-2.5 5 0l-2.5 3Z"/><rect x="49" y="1" width="25" height="12" rx="4" stroke="currentColor" fill="none" opacity=".6"/><rect x="51" y="3" width="21" height="8" rx="2"/><path d="M76 5q4 2 0 4Z"/></svg></aside>`
const header='<header>East Peak &nbsp;·&nbsp; Mount Tamalpais</header>'
const days='<div class="days">'+dayNames.map((d,i)=>'<button data-day="'+i+'">'+d+'</button>').join('<span>·</span>')+'</div>'
const scale='<div class="scale"><span>5 am</span><span>7 am</span><span>9 am</span><span>11 am</span></div>'
const footer='<label class="watch">Alert me if the sky changes<input type="checkbox" switch role="switch"></label><footer><button>Back</button><button>Use this time</button></footer>'
const slider='role="slider" tabindex="0" aria-label="Forecast time" aria-valuemin="300" aria-valuemax="660"'
const format=m=>Math.floor(m/60)+':'+String(m%60).padStart(2,'0')
const range=i=>windows[i]?windows[i].map(format).join(' to '):'No clear window'
function profile(day){
 const ridge='M0 82L0 73 15 67 21 69 35 61 46 60 57 54 65 55 76 52 87 44 95 43 108 39 119 32 126 34 133 27 139 24 144 15 151 14 163 25 170 25 178 33 187 34 198 42 214 47 227 45 244 54 262 57 279 66 286 64 303 72 322 70 345 76V88H0Z'
 const fog=Array.from({length:116},(_,i)=>{
  const x=i*3,span=windows[day],mid=span?((span[0]+span[1])/2-300)*345/360:146
  const y=[11,12,7][day]+[13,36,1][day]*Math.exp(-((x-mid)**2)/[750,2350,800][day])+Math.sin(x*.081)*2+Math.sin(x*.17)*1.3
  return x+' '+y.toFixed(1)
 }).join(' L')
 return `<button data-day="${day}" class="day" aria-label="${full[day]}, ${range(day)}"><span><b>${full[day]}</b><small>${range(day)}</small></span>
 <svg viewBox="0 0 345 88" preserveAspectRatio="none" aria-hidden="true">
 <defs><clipPath id="cut${day}"><path d="${ridge}"/></clipPath>
 <linearGradient id="air${day}" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="#e5ebe7"/></linearGradient>
 <linearGradient id="fog${day}" x2="0" y2="1"><stop stop-color="#adcad0" stop-opacity=".86"/><stop offset=".68" stop-color="#e6f0f1" stop-opacity=".79"/><stop offset="1" stop-color="#ebf2ef" stop-opacity=".06"/></linearGradient></defs>
 <path d="M0 0H345V88H0Z" fill="url(#air${day})"/>
 <path d="M0 66L32 52 70 61 121 40 190 53 233 32 252 38 270 36 345 53V88H0Z" fill="#a0b5ab" opacity=".62"/>
 <path d="${ridge}" fill="#658071"/>
 <g clip-path="url(#cut${day})"><path d="M151 14L146 36 172 72 151 59 171 88H342V0Z" fill="#284938"/>
 <path d="M150 14L115 57 130 49 91 88H42L131 32Z" fill="#819787"/>
 <path d="M147 14L172 21 185 60Z" fill="#41634d"/>
 ${Array.from({length:10},(_,i)=>'<path d="M0 '+(54+i*5)+'Q74 '+(73+i*4)+' 145 '+(19+i*7)+'Q214 '+(74+i*4)+' 345 '+(64+i*4)+'" stroke="#f0f4e6" fill="none" opacity=".22"/>').join('')}</g>
 <path d="M${fog}V82H0Z" fill="url(#fog${day})"/>
 <path d="M${fog}" fill="none" stroke="#80a5b0" stroke-width="1.2"/>
 </svg></button>`
}
const palette=['#23304a','#424e6c','#7b808b','#b99880','#df8752','#fbaf59','#ffc679','#ffd79a','#f1c7a2','#e4c9b6','#dacdc2','#cad2d5','#b4cbd7','#9abfd7','#8bb5d2','#78abca','#659cc4','#588fbd']
const scenes={
 scene:`<div class="mountain" data-skin="Ink"><canvas width="786" height="1088"></canvas></div><h1></h1>${days}<div class="label"><strong></strong><span></span></div><div class="rail" ${slider}></div>`,
 section:`<h1>Above the clouds</h1><p class="caption"><i class="key"></i> Cloud layer &nbsp;·&nbsp; <span></span></p><div class="charts">${[0,1,2].map(profile).join('')}</div>`,
 photo:`<div class="image"><img src="photos/fog.jpg" alt="Sunlight on low fog over Mount Tamalpais"></div><h1></h1><p class="caption"></p>${days}<div class="strip" ${slider}>${palette.map((color,i)=>'<i style="background:linear-gradient('+color+','+palette[Math.min(i+1,17)]+')"></i>').join('')}</div>`
}
for(const [key,body] of Object.entries(scenes)){
 const a=document.createElement('article')
 a.className=key
 a.innerHTML=status+header+body+scale+footer
 document.querySelector('main').append(a)
 const q=s=>a.querySelector(s)
 let day=1,m=446,down
 const control=q('.rail,.charts,.strip')
 function paint(){
   const time=format(m)+' AM',win=windows[day],good=win&&m>=win[0]&&m<=win[1]
   a.style.setProperty('--x',(m-300)/3.6+'%')
   a.querySelectorAll('[data-day]').forEach(el=>el.setAttribute('aria-pressed',Number(el.dataset.day)===day))
   if(key!=='section'){control.setAttribute('aria-valuenow',m);control.setAttribute('aria-valuetext',time)}
   if(key==='scene'){
    q('h1').innerHTML=win?'Above the clouds<br>'+range(day):'Clouds may cover<br>the summit'
    q('strong').textContent=time
    q('.label span').textContent=good?'Good chance':'Low chance'
    const c=q('canvas')
    c.dataset.hour=m/60;c.dataset.angle=-.17;c.dataset.zoom=1.35
    c.dataset.sea=win?Math.min(808,655+Math.abs(m-450)*(day?2.7:6.6)):808
    const light=Math.min(1,(m-300)/145)
    c.style.filter='brightness('+(.54+.48*light)+')'
    a.style.setProperty('--air',m<390?'#a0aec3':m<510?'#d8d9d5':'#b4d5e6')
    drawTerrain(c)
   }else if(key==='section'){
    q('.caption span').textContent=dayNames[day]+' '+time+' · '+(good?'Good chance':'Low chance')
   }else{
    q('h1').textContent=time
    q('.caption').textContent=good?'Good chance above the clouds':'Low chance above the clouds'
    q('img').style.filter='brightness('+Math.min(1.08,.52+(m-300)/308)+') saturate('+(1.1-Math.abs(m-446)/330)+') hue-rotate('+((m-446)*-.08)+'deg)'
   }
 }
 function scrub(x){
  const r=control.getBoundingClientRect()
  m=Math.min(660,Math.max(300,Math.round(300+(x-r.left)/r.width*360)))
  if(Math.abs(m-446)<4)m=446
  paint()
 }
 a.addEventListener('pointerdown',e=>{
  if(e.target.closest('footer,label'))return
  const target=e.target.closest('[data-day]')
  if(target)day=Number(target.dataset.day)
  q('footer button:last-child').textContent='Use this time'
  const onBar=!!e.target.closest('.rail,.strip,.charts')
  down={x:e.clientX,bar:onBar,scene:e.target.closest('.mountain')}
  a.setPointerCapture(e.pointerId)
  if(onBar)scrub(e.clientX);else paint()
 })
 a.onpointermove=e=>{if(down&&(down.bar||down.scene))scrub(e.clientX)}
 a.onpointerup=e=>{
  if(down&&!down.bar&&Math.abs(e.clientX-down.x)>64&&!down.scene){day=(day+(e.clientX<down.x?1:2))%3;paint()}
  down=null
 }
 a.onpointercancel=()=>down=null
 q('.days,.charts').style.touchAction='pan-y'
 a.onkeydown=e=>{
  if(e.key==='ArrowLeft'||e.key==='ArrowRight'){e.preventDefault();m=Math.min(660,Math.max(300,m+(e.key==='ArrowLeft'?-5:5)));paint()}
  else if(e.target.dataset.day&&[' ','Enter'].includes(e.key)){day=Number(e.target.dataset.day);paint()}
 }
 q('footer button').onclick=()=>{day=1;m=446;paint();q('footer button:last-child').textContent='Use this time'}
 q('footer button:last-child').onclick=e=>e.target.textContent=dayNames[day]+' · '+format(m)
 paint()
}
