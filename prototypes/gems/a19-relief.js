// The illustrated final approach used in the A10 ticket, projected with the
// same camera as the original East Peak mesh. These are not recorded tracks.
const track=Array.from({length:161},(_,i)=>{
 const t=i/160,x=34+55*t,y=101-6*t+Math.sin(18*t)*2.4+Math.sin(32*t)*.8
 const l=Math.floor(x),r=Math.floor(y),f=x-l,g=y-r
 const h=j=>grid[axis(l,j)]*(1-f)+grid[axis(l+1,j)]*f
 return {x,y,z:h(r)*(1-g)+h(r+1)*g}
})
const point=t=>track[Math.round(160*t)]
const feet=t=>Math.round(point(t).z/.3048)
function relief(canvas,style,orbit=0){
 const w=canvas.offsetWidth,h=canvas.offsetHeight
 const [angle,pitch,rise,zoom,center]=[
  [-.3,.55,.119,1.32,.49],[.02,.39,.082,1.32,.53],[-.14,.525,.103,1.24,.56]
 ][style-1]
 const yaw=angle+orbit
 const k=.024*zoom,kz=Math.min(.035,k*w/h)
 function coords({x,y,z}){
   const c=Math.cos(yaw),s=Math.sin(yaw),v=(x-78)*s+(y-119)*c
   return {u:((x-78)*c-(y-119)*s)*k,v:((z-666)*rise-v*pitch)*kz,depth:1-v*.002}
 }
 const projected=track.map(coords)
 const offset=key=>-(Math.max(...projected.map(p=>p[key]))+Math.min(...projected.map(p=>p[key])))/2
 const dx=offset('u'),dy=offset('v')+1-2*center
 const path=projected.map(p=>[w*(1+(p.u+dx)/p.depth)/2,h*(1-(p.v+dy)/p.depth)/2])
 trailLight.draw(canvas,w,h,[yaw,k,kz,dx],[pitch,rise,dy],.45)
 return path
}
function routeView(cls=''){
 return '<div class="relief '+cls+'" role="slider" tabindex="0" aria-label="Review the East Peak approach"><canvas></canvas><svg aria-hidden="true"></svg></div>'
}
function elevationView(){
 return '<div class="elevation" role="slider" tabindex="0" aria-label="Scrub elevation"><svg aria-hidden="true"></svg></div>'
}
function follow(a,style,end,change,pins=[]){
 const map=a.querySelector('.relief'),profile=a.querySelector('.elevation')
 let screen=relief(map.querySelector('canvas'),style)
 const last=Math.round(end*160)
 let route=screen.map(([x,y])=>x.toFixed(2)+','+y.toFixed(2))
 const ridge=track.map(({z},i)=>[profile?i/160*profile.offsetWidth:0,56-(z-614)*.29])
 const ridgeLine=ridge.map(p=>p.join(',')).join(' ')
 const marker=(x,y)=>'<circle cx="'+x+'" cy="'+y+'" r="10" fill="white" stroke="#142b48" stroke-width="2"/><circle cx="'+x+'" cy="'+y+'" r="6" fill="#142b48"/>'
 let current=last
 function paint(index){
   current=Math.max(0,Math.min(last,index))
   const [x,y]=screen.at(-1),svg=map.querySelector('svg')
   svg.innerHTML='<g fill="none" stroke-linejoin="round" stroke-linecap="round"><polyline points="'+route.join(' ')+'" stroke="#142b48" stroke-width="6"/>'+
    '<polyline points="'+route.join(' ')+'" stroke="white" stroke-dasharray="1 7" stroke-width="3"/>'+
    '<polyline points="'+route.slice(0,last+1).join(' ')+'" stroke="#ff8f4d" stroke-width="3.5"/></g>'+
    '<path d="M'+x+' '+y+'v-22l15 6-15 6" fill="white" stroke="#142b48" stroke-width="2"/>'+
    pins.map(t=>{const [u,v]=screen[Math.round(t*160)];return '<circle cx="'+u+'" cy="'+v+'" r="5" fill="white" stroke="#142b48" stroke-width="2"/>'}).join('')+
    (current!==last?'<circle cx="'+screen[last][0]+'" cy="'+screen[last][1]+'" r="5" fill="#142b48" stroke="white" stroke-width="2"/>':'')+(current===last?marker(...screen[current]):'<g transform="translate('+screen[current].join(' ')+')"><circle cy="10" r="19" fill="#ffffff66" stroke="white" stroke-width="1.5"/><path d="M0 0V-26" stroke="white" stroke-width="2"/>'+marker(0,-26)+'</g>')
   if(profile){
     const [u,v]=ridge[current]
     profile.querySelector('svg').innerHTML='<polygon points="0,60 '+ridgeLine+' '+profile.offsetWidth+',60" fill="#e2ebf2"/><polyline points="'+ridgeLine+'" stroke="#142b48" stroke-width="1.6" fill="none"/>'+
       '<path d="M'+u+' 4V60" stroke="#0b0c0e" stroke-width="1.5"/><circle cx="'+u+'" cy="'+v+'" r="5" stroke="#142b48" stroke-width="2" fill="#ff8f4d"/>'
   }
   for(const control of [map,profile].filter(Boolean)){
    control.setAttribute('aria-valuenow',current)
    control.setAttribute('aria-valuetext',feet(current/160)+' feet, '+Math.round(100*current/160)+' percent of approach')
   }
   change(current===last?end:current/160)
 }
 for(const control of [map,profile].filter(Boolean)){
   control.setAttribute('aria-valuemin',0);control.setAttribute('aria-valuemax',last)
   const scrub=e=>{
    const r=control.getBoundingClientRect(),px=e.clientX-r.left,py=e.clientY-r.top
    if(control===profile)return paint(Math.round(160*px/r.width))
    let best=Infinity,at=0
    screen.slice(0,last+1).forEach(([x,y],i)=>{
     const distance=(px-x)**2+.15*(py-y)**2
     if(distance<best){best=distance;at=i}
    })
    paint(at)
   }
   let turn=false,down=0,angle=0,initial=0
   control.onpointerdown=e=>{
     const r=control.getBoundingClientRect()
     down=e.clientX;initial=angle
     turn=control===map&&style===1&&!screen.some(([x,y])=>Math.hypot(x+ r.left-e.clientX,y+r.top-e.clientY)<36)
     control.setPointerCapture(e.pointerId)
     if(!turn)scrub(e)
   }
   control.onpointermove=e=>{if(!control.hasPointerCapture(e.pointerId))return
    if(!turn)return scrub(e)
    angle=Math.min(.25,Math.max(-.18,initial+(e.clientX-down)*.004))
    screen=relief(map.querySelector('canvas'),style,angle)
    route=screen.map(([x,y])=>x.toFixed(2)+','+y.toFixed(2))
    paint(current)}
   control.onkeydown=e=>{
    const index={ArrowRight:current+1,ArrowLeft:current-1,Home:0,End:last}[e.key]
    if(index!==undefined){e.preventDefault();paint(index)}
   }
 }
 paint(last)
 return t=>paint(Math.round(t*160))
}
