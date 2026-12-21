// Selected A11 sun path. Illustrative January Saturday at East Peak. All times are local minutes.
const daylight=(()=>{
 const rise=446,set=1025,noon=(rise+set)/2,rad=Math.PI/180
 const clamp=x=>Math.max(0,Math.min(x,1))
 const angle=t=>(t-noon)*rad/4
 // Anchor the solar arc to the supplied rise and set. Civil twilight is −6°.
 const amplitude=Math.cos(37.9*rad)*Math.cos(-23*rad)
 const offset=Math.sin(-.833*rad)-amplitude*Math.cos(angle(rise))
 const height=t=>Math.asin(offset+amplitude*Math.cos(angle(t)))/rad
 const twilight=Math.acos((Math.sin(-6*rad)-offset)/amplitude)*4/rad
 const start=Math.round(noon-twilight)-60,end=Math.round(noon+twilight)+60
 const fraction=t=>(t-start)/(end-start)
 const pc=t=>100*fraction(t)+'%'
 const clock=t=>(Math.floor(t/60)%12||12)+':'+String(t%60).padStart(2,'0')+(t<720?' AM':' PM')
 const blend=(a,b,f)=>a.map((v,i)=>v+(b[i]-v)*clamp(f))
 function at(points,t){
   const k=points.findIndex(a=>a[0]>=t)
   if(k<1)return points.at(k).slice(1)
   const [x,...a]=points[k-1],[y,...b]=points[k]
   return blend(a,b,(t-x)/(y-x))
 }
 // Low, mid and high cloud fractions. Fog below the ridge has less effect
 // on the sky above it than overcast at the summit.
 const samples=[
  [[start,.13,.06,.12],[rise,.14,.03,.10],[540,.04,.06,.07],[end,.08,.04,.06]],
  [[start,.8,.19,.12],[410,.91,.14,.11],[rise,.9,.07,.08],[490,.74,.10,.10],
   [540,.04,.04,.07],[720,.01,.02,.04],[set,.06,.04,.10],[end,.13,.06,.09]],
  [[start,.71,.95,.82],[rise,.79,1,.96],[700,.84,1,.95],[end,.87,.91,.76]]
 ]
 // Colour stops in degrees of elevation, interpolated before applying cloud.
 const palette=[
   [-18,9,23,46],[-10,19,48,91],[-7,48,91,151],[-5,124,150,183],
   [-3.5,234,144,135],[-.8,255,150,67],[2,255,184,78],[5,255,216,141],
   [9,247,224,193],[13,172,210,234],[19,105,181,227],[31,52,145,210]
 ]
 function weather(t,day){
   const [low,mid,high]=at(samples[day],t),sun=height(t)
   const cover=clamp(low*.16+mid*.74+high*.42)
   const grey=blend([38,52,74],[182,192,203],(sun+12)/15)
   const rgb=blend(at(palette,sun),grey,cover).map(Math.round)
   const score=low-mid-.5*high
   const verdict=sun< -6?'Too dark to see the view':mid>.8?'Overcast at the summit':
     day===0?'Clear, with no fog below the peak':
     score>=.55?'Good chance above the clouds':score>=.2?'Fair chance above the clouds':
     low>.16?'Low cloud is clearing':Math.abs(t-set)<=12?'Clear skies at sunset':'Mostly clear over East Peak'
   // Average of the top 88 pt of the 393 × 324 hills crop. Bring the
   // photographed sky through in the transition from gold to daylight.
   const skyDetail=scene(t,day)==='day'?clamp((sun-5)/3)*clamp((16-sun)/5):0
   const wash=blend(rgb,[226,224,245],skyDetail).map(Math.round)
   return {rgb,wash,skyDetail,verdict,cover,sun}
 }
 const color=rgb=>'rgb('+rgb.join(' ')+')'
 function ink(rgb){
   const l=rgb.map(c=>c<=10?c/3294.6:((c/255+.055)/1.055)**2.4)
   return l[0]*.2126+l[1]*.7152+l[2]*.0722>.18?'#010306':'#ffffff'
 }
 const phase=t=>Math.min(Math.abs(t-rise),Math.abs(t-set))
 const levels=Array.from({length:end-start+1},(_,i)=>i+start)
 const curveY=t=>12+88*(height(noon)-height(t))/(height(noon)-height(start))
 const d=levels.map((t,i)=>(i?'L':'M')+(345*fraction(t)).toFixed(2)+' '+curveY(t).toFixed(2)).join('')
 const arc='<svg viewBox="0 0 345 112" preserveAspectRatio="none" aria-hidden="true"><path d="'+d+'" fill="none" stroke="white" stroke-width="1.5"/></svg>'
 const labels=[360,540,720,900,1080].map((t,i)=>'<span style="left:'+pc(t)+'">'+['6 am','9 am','Noon','3 pm','6 pm'][i]+'</span>').join('')
 function scene(t,day){
   if(height(t)<-6)return 'night'
   if(day===2)return 'overcast'
   if(Math.abs(t-set)<44)return 'sunset'
   if(day===1&&t<500)return 'sunrise'
   return 'day'
 }
 const photos={sunrise:'fog',day:'hills',sunset:'sun',overcast:'walk',night:'mist'}
 const cases=[
   ['Sunrise · Dragging',rise,1,true],['Noon',720,1],['Sunset',set,1],
   ['Overcast',600,2],['No good window',515,0],['Night',1085,1]
 ]
 function setPhoto(p,t,day){
   const period=scene(t,day)
   p.dataset.period=period
   if(period==='sunrise'){
     if(p.matches('.place'))el(p,'.credits').lastChild.textContent='Photo by Taisia Karaseva'
     el(p,'.hero img').src='photos/'+(p.matches('.place')?'gold':p.matches('.ticket')?'sun':'fog')+'.jpg'
   }else{
     const pic=photos[period]
     el(p,'.hero img').src='photos/'+pic+'.jpg'
     if(p.matches('.place'))el(p,'.credits').lastChild.textContent='Photo by '+({sun:'Ronan Furuta',hills:'Spencer DeMera',walk:'Kevin Wolf',mist:'Karthik Sreenivas'})[pic]
     p.style.setProperty('--moment',color(weather(t,day).rgb))
   }
 }
 function grade(p,t,day){
   const {wash,skyDetail,verdict,sun}=weather(t,day)
   const band=el(p,'.skyband')
   const period=scene(t,day)
   p.dataset.period=period
   p.style.setProperty('--wash',color(wash))
   p.style.setProperty('--wash-opacity',1-.82*skyDetail)
   p.style.setProperty('--sky-ink',ink(wash))
   p.style.setProperty('--sunlight',day===1?clamp(1-(Math.abs(t-rise)-5)/42):0)
   p.style.setProperty('--dusk',day!==2?clamp(1-(Math.abs(t-set)-6)/44):0)
   p.style.setProperty('--light',.30+.73*clamp((sun+10)/9))
   p.style.setProperty('--clear',day===2?0:clamp((t-(day===1?485:395))/55)*clamp((set-t)/45))
   p.style.setProperty('--dark',clamp((-sun-4)/6))
   p.style.setProperty('--tint',.025+.48*clamp((-sun-1)/11)+.18*clamp(sun/16))
   el(p,'h1').textContent=clock(t)
   el(p,'.copy p').textContent=verdict
   band.setAttribute('aria-valuenow',t)
   band.setAttribute('aria-valuetext',weekdays[day]+' '+clock(t)+'. '+verdict)
   band.style.setProperty('--pos',pc(t))
   band.style.setProperty('--sun-y',curveY(t)+'px')
   const w=forecast[day].window
   if(w){
     const label=t>=w[0]&&t<=w[1]?'Good window':'Day’s best window'
     el(p,'.window span').textContent=label+' · '+clock(w[0]).slice(0,-3)+' – '+clock(w[1])
   }
   const unavailable=t<440||period==='night'
   const use=el(p,'.filled')
   use.disabled=unavailable
   use.textContent=unavailable?(t<440?'Earliest arrival · 7:20 AM':'After last light'):'Use this time'
 }
 function gradient(day){
   return 'linear-gradient(90deg,'+levels.filter((t,i)=>!(i%4)||t===end)
     .map(t=>color(weather(t,day).rgb)+' '+pc(t)).join(',')+')'
 }
 function configure(p,example){
   const model=example||state
   p.classList.add('solar')
   const hero=el(p,'.hero'),band=el(p,'.skyband'),days=el(p,'.days')
   hero.insertAdjacentHTML('afterbegin',photo('walk','ridgeView')+photo('hills','clearView')+photo('mist','darkView')+photo('sun','duskView'))
   p.insertBefore(el(p,'.copy'),el(p,'section'))
   band.setAttribute('aria-valuemin',start)
   band.setAttribute('aria-valuemax',end)
   band.innerHTML='<div class="skycolor">'+arc+'</div><i class="pin"></i>'
   el(p,'.scale').innerHTML=labels
   const alert=el(p,'input')
   alert.checked=model.alert
   alert.onchange=()=>model.alert=alert.checked
   function refresh(){
     const {day,time}=model
     days.querySelectorAll('button').forEach((b,i)=>b.setAttribute('aria-pressed',day===i))
     band.style.setProperty('--strip',gradient(day))
     const w=forecast[day].window,line=el(p,'.window i')
     if(w){
       line.style.left=pc(w[0])
       line.style.width=100*(w[1]-w[0])/(end-start)+'%'
     }
     line.hidden=!w
     if(!w)el(p,'.window span').textContent=day===2?'Cloud cover all day':'No good window today'
     grade(p,time,day)
   }
   days.querySelectorAll('button').forEach((b,i)=>b.onclick=e=>{
     e.stopPropagation();model.day=i;refresh()
   })
   function choose(t){
     model.time=Math.max(start,Math.min(end,Math.round(t)))
     grade(p,model.time,model.day)
   }
   const seek=x=>{
     const r=band.getBoundingClientRect(),t=start+(x-r.x)/r.width*(end-start)
     choose(phase(t)<4?(t<noon?rise:set):t)
   }
   band.onpointerdown=e=>{
     band.setPointerCapture(e.pointerId)
     band.classList.add('dragging')
     seek(e.clientX)
   }
   band.onpointermove=e=>{if(band.hasPointerCapture(e.pointerId))seek(e.clientX)}
   band.onlostpointercapture=band.onpointercancel=()=>band.classList.remove('dragging')
   band.onkeydown=e=>{
     const t=model.time
     const keys={Home:start,End:end,ArrowLeft:t-1,ArrowRight:t+1,ArrowDown:t-5,ArrowUp:t+5,PageDown:t-60,PageUp:t+60}
     if(Object.hasOwn(keys,e.key)){e.preventDefault();choose(keys[e.key])}
   }
   holdToPlan(p)
   refresh()
   band.classList.toggle('dragging',!!example?.dragging)
 }
 function review(){
   main.classList.add('daylight')
   for(const [name,time,day,dragging] of cases){
     const col=document.createElement('figure')
     col.innerHTML='<figcaption>'+name+'</figcaption>'
     col.append(mount('sky',{time,day,dragging,alert:day===2}))
     main.append(col)
   }
 }
 return {review,configure,setPhoto,start,end,height,weather,ink,clock,rise,set,cases,curveY}
})()
