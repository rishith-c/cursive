const group=params.get('board')
const reduced=matchMedia('(prefers-reduced-motion:reduce)')
function mount(){
 document.querySelectorAll('.phone').forEach(p=>{
 const id=p.classList[1]
 if(groups.dial.includes(id))p.classList.add('builder')
 if(styles[id]){p.classList.add('builder');p.dataset.skin=id;p.querySelector('h1').textContent=id}
 const colors=styles[p.dataset.skin||'Sage']
 if(p.matches('.builder,.relief')){
  p.style.setProperty('--model',colors[0]);p.style.setProperty('--sky',colors[3])
  p.querySelector('.hero').innerHTML=terrain(p.matches('.builder')?300:484)+'<div class="sunspot"></div>'
 }
 })
 document.querySelectorAll('canvas').forEach(c=>drawTerrain(c))
 document.querySelectorAll('.builder').forEach(p=>setSky(p, p.matches('.morning')?300:p.matches('.noon')?720:446))
 document.querySelectorAll('section:empty').forEach(e=>e.remove())

}
function show(key){
 if(board)return
 const id=Object.hasOwn(pages,key)?key:'discover'
 main.innerHTML=screen(id)
 history.replaceState({},'', '#'+id)
 mount()
}
if(board){
 if(params.has('type'))renderSpecimen()
 else {
 const list=groups[group]
 main.style.gridTemplateColumns='repeat('+(list.length===5?5:list.length%3===0?3:4)+',393px)'
 main.innerHTML=list.map(screen).join('')
 }
 mount()
}else show(location.hash.slice(1))
function setSky(p,m){
 const d=p.querySelector('.dial'),c=p.querySelector('canvas'),h=m/60
 const daylight=Math.max(0,Math.sin((h-5)/14*Math.PI))
 const sea=632+Math.min(172,Math.abs(h-7.43)*65)
 const clock=(Math.floor(h)%12||12)+':'+String(Math.floor(m%60)).padStart(2,'0')+(h<12?' AM':' PM')
 d.setAttribute('aria-valuenow',m);d.setAttribute('aria-valuetext',clock)
 d.querySelector('.needle').setAttribute('transform','rotate('+m/4+' 140 140)')
 d.querySelector('strong').textContent=clock
 d.querySelector('small').textContent=h<6?'Before dawn':h<8?'Sunrise':h<17?'Daylight':'Evening'
 d.querySelector('span').textContent=(sea>778?'Poor':sea>735?'Fair':'Good')+' chance'
 p.querySelector('.sunspot').style.cssText='left:'+Math.max(24,Math.min(86,24+(h-5)*5))+'%;top:'+(30-13*daylight)+'%;opacity:'+(h<6||h>19?.2:1)
 c.dataset.hour=h;c.dataset.sea=sea
 c.style.filter='brightness('+(.48+.45*daylight)+')'
 p.style.setProperty('--light-color',h<6?'#484d86':h<8?'#ffa650':'#67b9e4')
 p.style.setProperty('--air',h<6?'#394761':h<8?'#ffe8c8':'#a7d7f5')
 drawTerrain(c)
}

// Interruptible transitions. The recorder seeks these same animations in the real DOM.
const $=s=>main.querySelector(s)
const all=s=>Array.from(main.querySelectorAll(s))
const note=message=>{
 const n=document.querySelector('#notice')
 n.textContent=message
 clearTimeout(note.timer)
 note.timer=setTimeout(()=>n.textContent='',1900)
}
const spring='linear(0, .09 8%, .39 20%, .72 35%, .93 52%, 1.006 72%, 1)'
function animate(node,keys,duration=440,delay=0){
 if(!node)return
 return node.animate(reduced.matches?[{opacity:.35},{opacity:1}]:keys,{duration:reduced.matches?140:duration,delay,fill:'backwards',easing:spring})
}
function flight(c){
 if(!c||reduced.matches)return
 let start
 function step(now){
  if(!c.isConnected)return
  start??=now
  const t=Math.min(1,(now-start)/1600)
  drawTerrain(c,t*t*(3-2*t))
  if(t<1)requestAnimationFrame(step)
 }
 requestAnimationFrame(step)
}
function stitch(){
 const badge=$('.badge')
 if(!badge)return
 const frames=Array.from({length:51},(_,i)=>({clipPath:'inset(0 0 '+(100-2*i)+'% 0)',offset:i/50}))
 const a=animate(badge,frames,1240)
 if(!reduced.matches)a.effect.updateTiming({easing:'steps(60,end)'})
 animate(badge,[{transform:'rotateY(-32deg) rotate(-10deg)'},{transform:'rotateY(8deg)'},{transform:getComputedStyle(badge).transform}],1320)
}
function arrive(id,source){
 const image=source?.querySelector('img')?.getBoundingClientRect()
 const label=source?.querySelector('b,strong')?.getBoundingClientRect()
 show(id)
 const p=$('.phone')
 const box=p.getBoundingClientRect()
 if(id==='detail'&&image){
  const h=$('.hero'),dx=image.left-box.left,dy=image.top-box.top
  animate(h,[{transformOrigin:'0 0',transform:'translate('+dx+'px,'+dy+'px) scale('+image.width/box.width+','+image.height/h.offsetHeight+')',borderRadius:'28px'},{transformOrigin:'0 0',transform:'none',borderRadius:'0'}],500)
  const title=$('.title h1'), end=title.getBoundingClientRect()
  if(label)animate(title,[{transformOrigin:'left top',transform:'translate('+(label.left-end.left)+'px,'+(label.top-end.top)+'px) scale(.5)',color:'#20251e'},{transformOrigin:'left top',transform:'none',color:'#fff'}],500)
  for(const n of all('section,footer,.title p,.bar'))animate(n,[{opacity:0},{opacity:1}],320,180)
 }else animate(p,[{opacity:.3,transform:'translateY(18px)'},{opacity:1,transform:'none'}],320)
 if(id==='results'){
  animate($('.title'),[{transform:'translateY(72px)'},{transform:'none'}])
  all('.result').forEach((el,i)=>animate(el,[{transform:'translateY(64px) rotate(3deg)',opacity:0},{transform:'none',opacity:1}],400,64*i))
 }
 if(id==='ticket'){
  animate($('.paper'),[{transform:'perspective(700px) rotateX(-76deg) scale(.74)',transformOrigin:'top'},{transform:'perspective(700px) rotateX(1.5deg)',transformOrigin:'top'}],500)
  flight($('canvas'))
 }
 if(id==='vote')all('.ballot i').forEach((el,i)=>animate(el,[{width:'0px'},{width:getComputedStyle(el).width}],420,i*48))
 if(id==='live'){
  const chart=$('.skyline path')
  if(chart){chart.style.strokeDasharray='1';animate(chart,[{strokeDashoffset:1},{strokeDashoffset:0}],460)}
  all('.pin').forEach((el,i)=>animate(el,[{translate:'-28px 44px'},{translate:'0 0'}],480,i*32))
 }
 if(id==='summit')stitch()
 if(id==='summary')turn()
 if(id==='film')flight($('canvas'))
}
function turn(){
 const post=$('.post')
 if(!post)return
 animate(post,[{transform:'perspective(720px) rotateY(165deg)'},{transform:'perspective(720px) rotateY(86deg)'},{transform:'none'}],540)
}
function tear(join=false){
 const root=$('.phone'),from=$(join?'.guest footer .primary':'.miniTicket')
 if(!from)return
 const origin=from.getBoundingClientRect(),bounds=root.getBoundingClientRect()
 const targets=all(join?'.attend img':'.picked img')
 targets.forEach((el,i)=>{
  const b=el.getBoundingClientRect()
  const stub=document.createElement('div')
  stub.className='tear';stub.textContent='East Peak'
  stub.style.left=origin.left-bounds.left+origin.width-96+'px'
  stub.style.top=origin.top-bounds.top+'px';root.append(stub)
  const end='translate('+(b.left-origin.right+72)+'px,'+(b.top-origin.top)+'px) rotate(-14deg) scale(.28)'
  animate(stub,[{transform:'none',opacity:1},{transform:'translate(12px,12px) rotate(14deg)',opacity:1},{transform:end,opacity:0}],520,i*36).finished.then(()=>stub.remove())
  animate(el,[{scale:'.8'},{scale:'1.12'},{scale:'1'}],240,280)
 })
}
function occupy(seat){
 const target=seat?.closest('.seats')?seat:all('.seats button')[2]
 if(!target||target.querySelector('img'))return
 target.innerHTML=face(5)+'You'
 animate(target.firstChild,[{transform:'translate(-86px,-124px) scale(1.65)'},{transform:'none'}])
 $('.cars section p').textContent='You’re riding with Maya. One seat left.'
}
const holdActions=['start','finish','join','create']
function commit(b){
 const a=b.dataset.do
 if(a==='join'){
  const p=$('.guest')
  const slip=document.createElement('div')
  slip.className='joinSlip'
  slip.innerHTML=face(5)+'<span>East Peak<small>Jamie · Sat, Jan 2</small></span>'+icon('check',28)
  p.append(slip)
  animate(slip,[{transform:'translateY(164px) rotateX(-36deg)'},{transform:'translateY(128px) rotate(4deg)'},{transform:'translateY(-18px) rotate(-1deg)'},{transform:'none'}],580)
  $('.attend').style.visibility='hidden'
  b.textContent='You’re in';b.dataset.do='ticket';slideTime=performance.now()+400
  $('.attend .faces').insertAdjacentHTML('afterbegin',face(5))
  animate($('.attend .face'),[{transform:'translateY(128px)'},{transform:'none'}])
 }else arrive({start:'live',finish:'summit',create:'invite'}[a])
}
function active(button){
 for(const sibling of button.parentElement.children)if(sibling.matches('button'))sibling.classList.toggle('active',sibling===button)
}
function swipe(dir){
 const p=$('.phone'),id=p.classList[1]
 if(formats.includes(id)){arrive(formats[(formats.indexOf(id)+dir+5)%5]);return}
 const slides=id==='welcome'?[['forest','Say the view'],['road','We plan it'],['rock','Bring your friends']]:[['look','Kevin Wolf'],['fog','Cedric Letsch'],['ridge','Aaron Lee'],['mist','Karthik Sreenivas']]
 const i=(Number(p.dataset.slide||0)+dir+slides.length)%slides.length
 p.dataset.slide=i
 p.style.setProperty('--picture','url(photos/'+slides[i][0]+'.jpg)')
 if(id==='welcome')$('.title h1').textContent=slides[i][1]
 else $('.quiet').textContent=(i+1)+' of 4'
 $('.title p').textContent=id==='welcome'?(i+1)+' of 3 · Swipe to explore':slides[i][1]+' · Unsplash'
 animate($('.hero'),[{opacity:.3},{opacity:1}])
}
let drag,holdTimer,holdButton,slideTime=0
const touches=new Map()
function scrub(e){
 const r=drag.el.getBoundingClientRect()
 let m=Math.round((Math.atan2(e.clientX-r.left-r.width/2,r.top+r.height/2-e.clientY)+Math.PI*2)*720/Math.PI)%1440
 if(Math.abs(m-446)<8)m=446
 setSky($('.builder'),m)
}
function startGesture(e){
 const b=e.target.closest('button')
 if(b&&holdActions.includes(b.dataset.do)){
  holdButton=b;void b.offsetWidth;b.classList.add('holding')
  holdTimer=setTimeout(()=>{b.classList.remove('holding');commit(b);holdButton=null},600)
  return
 }
 const el=e.target.closest('.builder .dial,canvas,.badge,.storycard,.welcome .hero,.photos .hero,.detail .hero')
 if(!el)return
 el.setPointerCapture(e.pointerId)
 touches.set(e.pointerId,[e.clientX,e.clientY])
 drag={el,x:e.clientX,y:e.clientY,angle:Number(el.dataset.angle||.26)}
 if(el.matches('.dial')){el.closest('.builder').classList.add('scrubbing');scrub(e)}
}
function moveGesture(e){
 if(!drag)return
 const {el,x,y,angle}=drag,dx=e.clientX-x,dy=e.clientY-y
 touches.set(e.pointerId,[e.clientX,e.clientY])
 if(Math.abs(dx)+Math.abs(dy)>8)slideTime=performance.now()
 if(el.matches('.dial'))scrub(e)
 else if(el.matches('canvas')){
   if(touches.size===2){
    const [a,b]=Array.from(touches.values()),length=Math.hypot(a[0]-b[0],a[1]-b[1])
    drag.initial??=length/Number(el.dataset.zoom||1)
    el.dataset.zoom=Math.max(.78,Math.min(2.6,length/drag.initial))
   }else el.dataset.angle=angle+dx/110
   drawTerrain(el)
 }else if(el.matches('.badge'))el.style.transform='perspective(480px) rotateY('+dx*.65+'deg) rotateX('+(-dy*.4)+'deg)'
 else if(el.closest('.detail'))pull(dy)
}
function pull(dy){
 const h=$('.detail .hero')
 if(!h)return
 h.style.transformOrigin='top'
 h.style.transform='translateY('+Math.min(0,dy)*.45+'px) scale('+(1+Math.max(0,dy)/780)+')'
 h.style.filter='blur('+Math.max(0,-dy)/32+'px) brightness('+Math.max(.6,1+Math.min(0,dy)/570)+')'
 $('.title').style.transform='translateY('+Math.max(-236,Math.min(32,dy))+'px)'
}
function release(e){
 clearTimeout(holdTimer);holdButton?.classList.remove('holding');holdButton=null
 touches.delete(e.pointerId)
 if(!drag)return
 const {el,x}=drag
 if(el.matches('.storycard,.welcome .hero,.photos .hero')&&Math.abs(e.clientX-x)>44)swipe(e.clientX<x?1:-1)
 if(el.matches('.dial'))el.closest('.builder').classList.remove('scrubbing')
 if(el.matches('.badge'))el.style.transform=''
 if(el.closest('.detail'))pull(0)
 if(!touches.size)drag=null
}
function respond(e){
 const b=e.target.closest('button')
 if(!b||performance.now()-slideTime<180)return
 const a=b.dataset.do
 if(holdActions.includes(a)){if(e.detail===0)commit(b);else note('Press and hold to confirm.');return}
 if(a==='seat')return occupy(b)
 if(a==='turn')return turn()
 if(a==='flight')return flight(b.querySelector('canvas'))
 if(a==='send'){tear();b.classList.add('holding');setTimeout(()=>arrive('ticket'),600);return}
 if(a==='example'||a==='mic')return arrive($('.chat')?'chat':'results')
 if(a==='price'){active(b);$('.terms b').textContent=b.lastElementChild.textContent;return}
 if(a==='toggle'){
  b.classList.toggle('on');b.setAttribute('aria-pressed',b.classList.contains('on'))
  const name=$('.placename')
  if(name){name.hidden=b.classList.contains('on');$('.storycard .badge')?.toggleAttribute('hidden',name.hidden)}
  return
 }
 if(a==='choose'||a==='save'||a==='filter'){const state=b.classList.toggle({choose:'picked',save:'marked',filter:'active'}[a]);b.setAttribute('aria-pressed',state);return}
 if(['day','select','rsvp'].includes(a)){
  active(b)
  if(a==='day')setSky($('.builder'),[425,446,495][Array.from(b.parentNode.children).indexOf(b)])
  if(a==='rsvp')$('.guest .primary').textContent=['I’m in','Maybe','Can’t go'][Array.from(b.parentNode.children).indexOf(b)]
  return
 }
 if(a==='check'){b.querySelector('svg').outerHTML=icon(b.classList.toggle('unchecked')?'plus':'check');return}
 if(a==='claim'){
  const item=b.closest('footer')?$('.claim:has(small)'):b
  if(item)item.lastElementChild.outerHTML=item.querySelector('small')?face(5):'<small>Claim</small>'
  return
 }
 if(a==='ballot'){b.querySelector('i').style.width='92%';b.querySelector('b').textContent='Vote added';return}
 if(a==='copy'){navigator.clipboard?.writeText('cursive://invite/TAM-72').then(()=>note('Invite copied')).catch(()=>note('Invite code TAM-72'));return}
 if(a==='reset')return show('kit')
 if(a==='edit')return arrive('setup')
 if(a==='trial'){note('Preview only. No purchase made.');return arrive('builder')}
 if(a==='credit')return note('Photo credits and elevation sources are in docs/media.md.')
 if(Object.hasOwn(pages,a))return arrive(a,b)
 note('Local preview only. No changes were sent.')
}
if(!board){
 main.addEventListener('click',respond)
 main.addEventListener('pointerdown',startGesture)
 main.addEventListener('pointermove',moveGesture)
 for(const name of ['pointerup','pointercancel','lostpointercapture'])main.addEventListener(name,release)
 main.addEventListener('keydown',e=>{
  if(e.target.matches('.dial')&&['ArrowRight','ArrowLeft'].includes(e.key)){
   e.preventDefault();setSky($('.builder'),(Number(e.target.getAttribute('aria-valuenow'))+(e.key==='ArrowRight'?15:1425))%1440)
  }
 })
 main.addEventListener('submit',e=>{
  e.preventDefault()
  const input=e.target.querySelector('input'),value=input.value.trim()
  if($('.chat')){
   if(!value)return
   const bubble=document.createElement('p');bubble.className='reply';bubble.textContent=value
   $('section').append(bubble);bubble.scrollIntoView({block:'nearest'});input.value='';return
  }
  if($('.find'))return arrive('friends')
  arrive('results')
  if(value)$('.title h1').textContent=value
 })
 main.addEventListener('input',e=>{
  const el=e.target
  if(el.type==='range'){
   $('output').textContent=el.value+' mi'
   el.style.setProperty('--pct',el.value*2+'%')
   $('.radius i').style.scale=.45+el.value/40
  }
  if(el.placeholder==='@jamie')$('#handle').textContent=/^@?[a-z0-9_]{3,20}$/i.test(el.value)?'Valid handle format':'Use 3–20 letters, numbers or underscores.'
 })
 window.addEventListener('hashchange',()=>show(location.hash.slice(1)))
}
