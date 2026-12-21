// Same January forecast and geometry for all four strips. Colour is a function
// of sun elevation, forecast cover and vertical position between zenith and horizon.
const {start,end,rise,set,weather,curveY,clock}=daylight
const {clamp,lab,rgb}=colour
const mix=(a,b,u)=>a.map((v,j)=>v+(b[j]-v)*u)
const smooth=t=>clamp(t)**2*(3-2*clamp(t))
const pct=m=>(m-start)/(end-start)
const axis=[360,540,720,900,1080]
const colours=hex=>lab(hex.match(/../g).map(c=>parseInt(c,16)/255))
const keys=[-18,-12,-6,0,6,12,20,32]
// Continuous tangents through the elevation samples in OKLab.
function spline(list){
 const points=list.split(' ').map(colours)
 const tangents=points.map((v,i)=>{
   const a=Math.max(0,i-1),b=Math.min(i+1,keys.length-1)
   return v.map((_,k)=>(points[b][k]-points[a][k])/(keys[b]-keys[a]))
 })
 return e=>{
   if(e<=keys[0])return points[0]
   const j=keys.findIndex(x=>x>=e)
   if(j<0)return points.at(-1)
   const i=j-1,h=keys[j]-keys[i],u=(e-keys[i])/h
   return mix(points[i],points[j],smooth(u)).map((v,k)=>v+h*u*(1-u)*((1-u)*tangents[i][k]-u*tangents[j][k]))
 }
}
const palettes=[
 null,
 ['101e36 243e5c 916c68 f1996b f6c795 e9dbbe 8cbdce 368cc4',
  '253857 536483 d09278 ffb56f f9d19b f6e6cb b1d9e7 66b5de'],
 ['081932 102a4b 254669 416686 4582ab 377eae 206ea3 145c99',
  '1b3251 555c75 d38779 ff914c ffd689 fff0cf dbedf5 b7e3f6'],
 ['071226 0b2139 18354d 214660 285875 2e6b8a 357996 277f9d',
  '1c3147 5f6472 b25c49 f48144 efb77f e1c7ab 9fc0c7 76b4c4']
].map(v=>v?.map(spline))
function draw(canvas,style,day){
 const ctx=canvas.getContext('2d'),w=canvas.width,h=canvas.height
 if(!style){
   const g=ctx.createLinearGradient(0,0,w,0)
   for(let m=start;m<=end;m+=10)g.addColorStop(pct(m),'rgb('+weather(m,day).rgb.join(' ')+')')
   ctx.fillStyle=g;ctx.fillRect(0,0,w,h);return
 }
 const pixels=ctx.createImageData(w,h),[top,bottom]=palettes[style]
 // Seeded triangular dither at the final 8-bit step. No animated grain.
 let seed=779
 const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
 for(let x=0;x<w;x++){
   const m=start+(end-start)*x/(w-1),{sun,cover}=weather(m,day)
   const zenith=top(sun),horizon=bottom(sun)
   const overcast=[.39+.44*smooth((sun+15)/24),-.012,-.021]
   for(let y=0;y<h;y++){
     const v=y/(h-1)
     const f=style===1?v:style===2?smooth((v-.12)/.89):smooth((v-.27)/.64)
     const c=mix(mix(zenith,horizon,f),overcast,cover*.84)
     const noise=(random()-random())*1.4,k=(y*w+x)*4
     rgb(c).forEach((n,j)=>pixels.data[k+j]=255*n+noise)
     pixels.data[k+3]=255
   }
 }
 ctx.putImageData(pixels,0,0)
}
const curve=Array.from({length:end-start+1},(_,i)=>(i?'L':'M')+(345*pct(i+start)).toFixed(2)+' '+curveY(i+start).toFixed(2)).join('')
const hours=axis.map((m,i)=>'<span style="left:'+100*pct(m)+'%">'+['6 am','9 am','Noon','3 pm','6 pm'][i]+'</span>').join('')
const root=document.querySelector('main')
for(const [i,caption] of ['Current','1','2','3'].entries()){
 const f=document.createElement('figure')
 f.innerHTML='<div class="specimen"><img class="horizon" src="photos/fog.jpg" alt=""><h1></h1><p></p>'+
   '<div class="days">'+['Fri','Sat','Sun'].map((d,k)=>'<button>'+d+'<small>'+(k===1?'Good':'Poor')+'</small></button>').join('')+'</div>'+
   '<div class="track" role="slider" tabindex="0" aria-label="Forecast time" aria-valuemin="'+start+'" aria-valuemax="'+end+'">'+
   '<canvas width="345" height="112"></canvas>'+(i===3?'<img class="ridge" alt="" src="photos/sun.jpg">':'')+
   '<svg viewBox="0 0 345 112" aria-hidden="true"><path d="'+curve+'" fill="none" stroke="white" stroke-width="1.5"/><circle fill="white" r="8"/></svg></div>'+
   '<div class="hours">'+hours+'</div><div class="interval"></div><div class="note"></div><small class="credit"></small></div><figcaption>'+caption+'</figcaption>'
 root.append(f)
}
const panels=Array.from(root.children)
let day=1,minute=rise
const credits={fog:'Cedric Letsch',sun:'Ronan Furuta',walk:'Kevin Wolf',mist:'Karthik Sreenivas',hills:'Spencer DeMera'}
function update(value){
 minute=Math.min(end,Math.max(start,Math.round(value)))
 const {sun,verdict}=weather(minute,day)
 const photo=sun< -6?'mist':day===2?'walk':Math.abs(minute-set)<45?'sun':minute<500&&day===1?'fog':'hills'
 for(const f of panels){
   const el=s=>f.querySelector(s)
   el('h1').textContent=clock(minute)
   el('p').textContent=verdict
   const hero=el('.horizon'),src='photos/'+photo+'.jpg'
   if(hero.getAttribute('src')!==src)hero.src=src
   el('.credit').textContent='Photo by '+credits[photo]
   el('circle').setAttribute('cx',Math.max(8,Math.min(337,pct(minute)*345)))
   el('circle').setAttribute('cy',curveY(minute))
   el('.track').setAttribute('aria-valuenow',minute)
   el('.track').setAttribute('aria-valuetext',clock(minute)+'. '+verdict)
   el('.note').textContent=day===1?((minute>=417&&minute<=490?'Good window':'Day’s best window')+' · 6:57 – 8:10 AM'):day===2?'Cloud cover all day':'No good window today'
 }
}
function chooseDay(value){
 day=value
 panels.forEach((f,i)=>{
   f.querySelectorAll('button').forEach((b,k)=>b.setAttribute('aria-pressed',k===day))
   const line=f.querySelector('.interval')
   line.style.marginLeft=100*pct(417)+'%'
   line.style.width=day===1?100*(490-417)/(end-start)+'%':'0'
   draw(f.querySelector('canvas'),i,day)
 })
 update(minute)
}
panels.forEach(f=>{
 f.querySelectorAll('button').forEach((b,k)=>b.onclick=()=>chooseDay(k))
 const bar=f.querySelector('.track')
 const scrub=e=>{
   const r=bar.getBoundingClientRect(),m=start+(end-start)*(e.clientX-r.left)/r.width
   update([rise,set].find(v=>Math.abs(m-v)<4)??m)
 }
 bar.onpointerdown=e=>{bar.setPointerCapture(e.pointerId);scrub(e)}
 bar.onpointermove=e=>{if(bar.hasPointerCapture(e.pointerId))scrub(e)}
 bar.onkeydown=e=>{
   const v={Home:start,End:end,ArrowLeft:minute-1,ArrowRight:minute+1,ArrowDown:minute-5,ArrowUp:minute+5}[e.key]
   if(v!==undefined){e.preventDefault();update(v)}
 }
})
chooseDay(1)
window.checkReview=()=>{
 for(const m of [rise,720,set]){
   update(m)
   for(const f of panels){
     if(f.querySelector('h1').textContent!==clock(m)||Math.abs(Number(f.querySelector('circle').getAttribute('cx'))-345*pct(m))>.01)throw Error('Sun position')
   }
 }
 update(rise)
}
