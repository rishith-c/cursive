// Same three local visits and final approach as A19. No sensor access.
document.body.classList.add('board')
const hikes=[
 {date:'Jan 5',photo:'fog',seconds:[1450,1460]},
 {date:'Dec 19',photo:'sun',seconds:[1488,1527]},
 {date:'Nov 29',photo:'gold',seconds:[1592,1710]}
]
const lengths=[1,.94],climbs=[228,704]
const sum=values=>values.reduce((a,b)=>a+b,0)
const miles=sum(lengths)
function mmss(seconds){
 const n=Math.round(seconds)
 return Math.floor(n/60)+':'+String(n%60).padStart(2,'0')
}
const best22=hikes.reduce((a,b)=>sum(a.seconds)<sum(b.seconds)?a:b)
const duration=s=>[Math.floor(s/60)?Math.floor(s/60)+' min':'',s%60?s%60+' sec':''].filter(Boolean).join(' ')
const difference=h=>sum(h.seconds)-sum(best22.seconds)
function row22(h,i){
 const note=h===best22?'Personal best':duration(difference(h))+' slower'
 return '<button class="outing" data-index="'+i+'">'+photo(h.photo)+'<span><b>'+h.date+'</b><small>'+note+'</small></span><span>'+mmss(sum(h.seconds))+'<small>moving</small></span></button>'
}
const head22=(label,sub)=>'<h1>'+label+'</h1><p>'+sub+'</p>'
function compare22(){
 return head22('East Peak','3 hikes on the same 1.94 mi route')+
 '<button class="open22">Splits '+icon('next',16)+'</button>'+
 '<div class="visitList">'+hikes.map(row22).join('')+'</div><div class="difference" aria-live="polite"></div>'
}
function select22(a,i){
 a.dataset.selected=i
 const hike=hikes[i]
 const other=hike===best22?hikes[+a.dataset.previous||1]:hike
 if(hike!==best22)a.dataset.previous=i
 const delta=best22.seconds.map((v,k)=>other.seconds[k]-v)
 const max=Math.max(...delta.map(Math.abs))
 const labels=['Mile 1','Last 0.94 mi']
 const after=delta[1]>delta[0]?'after mile 1':'in mile 1'
 a.querySelectorAll('.outing').forEach((b,j)=>b.setAttribute('aria-pressed',j===i))
 a.querySelector('.open22').setAttribute('aria-label','Splits for '+hike.date)
 a.querySelector('.difference').innerHTML='<b>Time gained on '+best22.date+' vs '+other.date+'</b>'+
 delta.map((v,k)=>'<div><span>'+labels[k]+'</span><i style="width:'+100*Math.abs(v)/max+'%"></i><span>'+duration(Math.abs(v))+'</span></div>').join('')+
 '<p>You gained more time '+after+'.</p>'
}
function splits22(h){
 const data=(name,index)=>'<b>'+name+'</b><span>'+mmss(h.seconds[index])+'</span><span>'+mmss(h.seconds[index]/lengths[index])+'</span><span>'+climbs[index]+' ft</span>'
 return head22('Splits','East Peak · '+h.date+' · 1.94 mi hike')+elevationView()+
 '<p class="read22" aria-live="polite"></p><div class="times22">'+
 '<div><span>Distance</span><span>Moving</span><span>Pace /mi</span><span>Climb</span></div>'+
 '<button>'+data('Mile 1',0)+'</button><button>'+data('Last 0.94 mi',1)+'</button>'+
 '<div><span>Total</span><span>'+mmss(sum(h.seconds))+'</span><span>'+mmss(sum(h.seconds)/miles)+'</span><span>'+sum(climbs)+' ft</span></div></div>'
}
function screen22(a,index=null){
 const isList=index===null
 a.innerHTML=status('8:52')+routeView()+'<button class="return22" aria-label="'+(isList?'History':'Compare visits')+'">'+icon('back')+'</button><div class="details22">'+(isList?compare22():splits22(hikes[index]))+'</div>'
 a.querySelector('.return22').onclick=()=>{
   if(isList)location.href='a19-memory.html?sheet#history'
   else screen22(a)
 }
 if(isList){
   select22(a,+(a.dataset.selected??1))
   a.querySelectorAll('.outing').forEach(button=>button.onclick=()=>select22(a,+button.dataset.index))
   a.querySelector('.open22').onclick=()=>screen22(a,+a.dataset.selected)
 }
 const rows=Array.from(a.querySelectorAll('.times22 button'))
 const cursor=follow(a,1,1,t=>{
   if(isList)return
   const i=t*miles<=1?0:1
   const start=i?1:0,elapsed=(i?hikes[index].seconds[0]:0)+hikes[index].seconds[i]*(t*miles-start)/lengths[i]
   rows.forEach((r,k)=>r.setAttribute('aria-pressed',k===i))
   a.querySelector('.read22').textContent=(t*miles).toFixed(2)+' mi · '+mmss(elapsed)+' moving · '+feet(t).toLocaleString('en-US')+' ft high'
   const path=a.querySelectorAll('.relief polyline')[2],pts=path.getAttribute('points').split(' ')
   const boundary=Math.round(160/miles)
   path.setAttribute('points',(i?pts.slice(boundary):pts.slice(0,boundary+1)).join(' '))
   const profile=a.querySelector('.elevation')
   profile.style.setProperty('--from',100*start/miles+'%')
   profile.style.setProperty('--to',100*(start+lengths[i])/miles+'%')
   profile.querySelector('circle').setAttribute('fill','#fff')
 },[])
 if(!isList){
   rows.forEach((r,i)=>r.onclick=()=>cursor((i?1+.94/2:.5)/miles))
   cursor(.68)
 }
}
window.ready=trailLight.ready.then(async()=>{
 for(const [label,index] of [['Compare',null],['Splits',0]]){
   const f=document.createElement('figure')
   f.innerHTML='<figcaption>'+label+'</figcaption><article></article>'
   main.append(f)
   screen22(f.querySelector('article'),index)
 }
 await Promise.all(Array.from(document.images,img=>img.decode()))
})
window.checkReview=()=>{
 const [left,right]=main.querySelectorAll('article')
 if(!right.querySelector('.read22').textContent.endsWith('2,317 ft high'))throw Error('Elevation label')
 if(difference(hikes[2])!==392||mmss(sum(hikes[0].seconds)/miles)!=='25:00')throw Error('Visit totals')
 for(const a of [left,right])if(a.querySelector('.details22').getBoundingClientRect().bottom>a.getBoundingClientRect().bottom-36)throw Error('Home clearance')
 for(let i=0;i<3;i++){
   left.querySelectorAll('.outing')[i].click()
   if(i===1&&!left.querySelector('.difference').textContent.includes('1 min 7 sec'))throw Error('Partial mile comparison')
   left.querySelector('.open22').click()
   if(!left.innerText.includes(hikes[i].date)||!left.innerText.includes(mmss(sum(hikes[i].seconds))))throw Error('Wrong visit')
   left.querySelector('.return22').click()
 }
 const profile=right.querySelector('.elevation')
 for(const [key,segment] of [['Home',0],['End',1]]){
   profile.dispatchEvent(new KeyboardEvent('keydown',{key}))
   if(right.querySelectorAll('.times22 button')[segment].getAttribute('aria-pressed')!=='true')throw Error('Profile selection')
 }
 for(const row of right.querySelectorAll('.times22 button')){
   row.click()
   if(row.getAttribute('aria-pressed')!=='true'||right.querySelector('.relief').ariaValueNow!==right.querySelector('.elevation').ariaValueNow)throw Error('Split focus')
 }
}
