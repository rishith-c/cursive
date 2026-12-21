// A21. Each phone is the first viewport. See TOKENS.md for the header and History layout.
document.body.classList.add('board')
glyphs.profile='M16 7a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM4 21a8 7 0 0 1 16 0Z'
const back21=(name='back')=>'<button class="round" aria-label="'+(name==='x'?'Close':'Back')+'">'+icon(name)+'</button>'
const hero21=(img,h,title,sub,control='back')=>'<div class="landscape" style="height:'+h+'px">'+photo(img)+'<div><h1>'+title+'</h1><p>'+sub+'</p></div></div>'+(control?back21(control):'')
const action21=(label,quiet='')=>'<footer>'+(quiet?'<button class="quiet">'+quiet+'</button>':'')+'<button class="filled">'+label+'</button></footer>'
const line21=(text,note)=>'<div><b>'+text+'</b><small>'+note+'</small></div>'
const fact21=(symbol,text,note)=>'<div class="fact">'+icon(symbol)+line21(text,note)+'</div>'
const strip21=(...labels)=>'<div class="strip">'+labels.map(l=>'<button>'+l+'</button>').join('')+'</div>'
const switch21=(label,on)=>'<button class="switchRow" role="switch" aria-checked="'+on+'">'+label+'<i></i></button>'
const avatar21=i=>photo('person'+i,'portrait')
const faces21=(host=false)=>'<div class="crew">'+(host?[5,0,1,-1]:[0,1,2,-1]).map(i=>'<button>'+(i<0?'<i>'+icon('plus',24)+'</i>':avatar21(i))+(i<0?'Add':['Maya','Eli','Theo','','','You'][i])+'</button>').join('')+'</div>'
const small21=(pic,text,sub)=>'<button class="sample">'+photo(pic)+'<span><b>'+text+'</b><small>'+sub+'</small></span></button>'
const saved21='<h1>Saved</h1><div class="tiles">'+small21('fog','East Peak','Peak')+small21('trail','Lands End','Trail')+'</div><h2>Been there</h2><div class="tiles">'+small21('hills','Mt. Davidson','Peak')+small21('coast','Rodeo Beach','Beach')+'</div>'
const nav21='<nav><button>'+icon('compass')+'Discover</button><button>'+icon('calendar')+'Plans</button><button aria-current="page">'+icon('profile')+'You</button></nav>'
function add21(key,title,note,body){
 const f=document.createElement('figure')
 f.className='v1'
 f.innerHTML='<figcaption>'+title+'<span>'+note+'</span></figcaption><article class="'+key+'">'+status('7:12')+body+'</article>'
 main.append(f)
}
const results21=(count=3)=>'<div class="inside top">'+back21()+'<h1>“A peak above the clouds”</h1><p>Near San Francisco · Saturday morning</p>'+
 [['fog','East Peak','14 mi','2,572','Good chance of clouds below'],['hills','Mount Davidson','4.2 mi','928','Low cloud near the summit'],['ridge','Mount Diablo','32 mi','3,849','Clear at sunrise']].slice(0,count).map(([pic,name,dist,height,forecast])=>'<button class="answer">'+photo(pic)+'<span><b>'+name+'</b><small>Peak · '+dist+' · '+height+' ft high</small><small>'+forecast+'</small></span></button>').join('')+'</div>'
add21('answers','Results','Compact list',results21()+action21('Open top pick','Filters'))
add21('place21','Place','Photo frost',hero21('gold',376,'East Peak','Peak · Mill Valley, CA')+
 '<button class="round bookmark" aria-label="Save">'+icon('save')+'</button><div class="inside"><h2>Above the clouds</h2><p>At 2,572 ft, the summit can sit above the fog. Face east for the sunrise.</p>'+
 fact21('cloud','Good chance of clouds below','Low clouds with clear sky above. The fog may lift by 9 AM.')+
 fact21('car','14 mi away','Drive time and parking come with the plan.')+
 strip21('Photo by Taisia Karaseva','Report a problem')+'</div>'+action21('Plan it',icon('location',18)+'Directions'))
const {rise:rise21,start:start21,end:end21}=daylight
const sx21=t=>345*(t-start21)/(end21-start21)
const path21=Array.from({length:end21-start21+1},(_,i)=>(i?'L':'M')+sx21(start21+i)+' '+daylight.curveY(start21+i)).join('')
add21('sky21','Sky','A17 · 2',hero21('fog',352,'7:26 AM','Good chance above the clouds','')+
 '<div class="placeLine">East Peak · Mill Valley, CA</div><div class="inside">'+strip21('Fri<small>Poor</small>','Sat<small>Good</small>','Sun<small>Poor</small>')+
 '<div class="forecast"><canvas width="345" height="112"></canvas><svg viewBox="0 0 345 112"><path d="'+path21+'" stroke="white" stroke-width="1.5" fill="none"/><circle r="8" cx="'+sx21(rise21)+'" cy="'+daylight.curveY(rise21)+'" fill="white"/></svg></div>'+
 '<div class="ticks"><span>6 am</span><span>9 am</span><span>Noon</span><span>3 pm</span><span>6 pm</span></div><div class="best">Good window · 6:57 – 8:10 AM</div></div>'+action21('Use this time','Back'))
add21('builder21','Plan builder','Photo frost',hero21('fog',300,'East Peak','Above the clouds')+
 '<div class="inside"><h2>When</h2><div class="when">'+line21('Saturday, Jan 16 · 7:26 AM','Sunrise · Good chance')+'<button>Change</button></div><h2>Who’s coming</h2>'+faces21(true)+switch21('Meet here first',false)+'</div>'+action21('Make the plan'))
add21('ticket21','Ticket','Photo and land',hero21('fog',288,'East Peak','Saturday, Jan 16 · Sunrise')+
 '<div class="inside"><h2>Above the clouds at 7:26 AM</h2><p>Leave at 6:15 AM · 53 min drive</p><div class="model"><canvas></canvas><svg aria-hidden="true"></svg><button aria-label="Fly the route">'+icon('play',20)+'</button></div>'+
 '<div class="scan"><img alt="Demo invite QR" src="demo-invite.svg">'+line21('Scan to join','Maya and Eli are coming')+'</div></div>'+action21('Invite friends',icon('location',18)+'Go'))
add21('chat21','Plan chat','Photo frost',hero21('fog',280,'Sunrise crew','East Peak · Saturday, Jan 16')+
 '<div class="inside"><button class="pinned">'+icon('calendar')+'Meet at 6:15 AM'+icon('next',18)+'</button>'+
 [[0,'Maya','I can drive. I have two seats left.'],[1,'Eli','I’ll take one. Is there room for my tripod?'],[0,'Maya','Yes, I’ll clear the trunk.'],[5,'You','I’ll bring water for everyone.']].map(([i,n,msg])=>'<div class="message21">'+avatar21(i)+'<div><b>'+n+'</b>'+msg+'</div></div>').join('')+
 strip21('Vote','Car seats','Packing')+'</div><div class="compose"><input aria-label="Message" placeholder="Message the crew"><button aria-label="Send">'+icon('send')+'</button></div>')
add21('pack21','Who brings what','Photo frost',hero21('fog',280,'Who brings what?','East Peak · Tap an item to claim it')+
 '<div class="inside">'+[['Water','You',5],['Headlamp'],['Snacks','Eli',1],['Blanket','Maya',0],['Camera'],['Extra layers']].map(([item,n,i])=>'<button class="item21">'+item+'<span>'+(n?n+avatar21(i):'Claim'+icon('plus',18))+'</span></button>').join('')+'</div>'+action21('Add item','Plan chat'))
add21('invite21','Invite','Photo frost',hero21('fog',340,'Who’s in?','Sunrise · Saturday, Jan 16')+
 '<div class="inside"><p>Tap a face to leave them out.</p>'+faces21()+strip21(icon('chat',18)+'Messages',icon('share',18)+'Share link')+'</div>'+action21('Send','Ticket'))
add21('filter21','Filters','Already fits','<div class="behind" inert>'+results21(1)+'</div><div class="drawer21"><h2>Show</h2>'+['Viewpoint','Peak','Beach','Trail','Park'].map((l,i)=>switch21(l,i!==2)).join('')+'</div>')
add21('you21','You','A19 · History','<div class="inside"><h1>You</h1><button class="history21"><div class="model"><canvas></canvas><svg aria-hidden="true"></svg></div><span>'+line21('8.12 mi this week','3 outings · 2,106 ft climbed')+'<b>History '+icon('next',16)+'</b></span></button>'+
 ['Saved','Been there','Settings','Go Pro'].map((label,i)=>'<button class="item21">'+label+'<span>'+(i<2?photo(i?'coast':'fog','portrait')+photo(i?'hills':'trail','portrait'):'')+icon('next',18)+'</span></button>').join('')+'</div>'+nav21)
add21('saved21','Saved','Already fits','<div class="inside top">'+back21()+saved21+'</div>')
add21('welcome21','Onboarding','Photo frost',hero21('bridge',566,'Find hidden gems near you','A quiet beach, a hill above the fog or a trail you’ve never tried.','')+
 '<div class="inside"><p>Use your location to see what’s close by.</p></div>'+action21('Use my location','Choose a city'))
add21('pay21','Paywall','Photo frost',hero21('hills',280,'Cursive Pro','7 days free','x')+
 '<div class="inside"><div class="rates">'+[['Yearly','$29.99','a year'],['Monthly','$4.99','a month']].map(([label,price,term],i)=>'<button aria-pressed="'+(!i)+'"><b>'+label+'</b><strong>'+price+'</strong><small>'+term+'</small></button>').join('')+'</div>'+
 '<small class="terms">After 7 days, your subscription renews at $29.99 a year until you cancel. Cancel anytime.</small>'+
 fact21('calendar','Unlimited plans','Free includes one plan a week. Joining is always free.')+fact21('peak','Every terrain style','Use Clay, Snow, Night and Blueprint alongside Sage.')+
 strip21('Restore','Terms','Privacy')+'</div>'+action21('Start 7 days free','Not now'))
window.ready=(async()=>{
 sunPath.draw(main.querySelector('.forecast canvas'),1)
 await Promise.all([...main.querySelectorAll('.landscape img,.sample img')].map(img=>{
   const box=img.parentElement
   if(box.classList.contains('sample'))return frostCard(img)
   const length=110
   return frostCard(img,null,[box.querySelector('div').offsetTop-length-6,length,15])
 }))
 await trailLight.ready
 for(const route of main.querySelectorAll('.model canvas')){
 const points=relief(route,1)
 const [x,y]=points.at(-1)
 route.nextElementSibling.innerHTML='<polyline points="'+points.map(p=>p.join(',')).join(' ')+'" fill="none" stroke="#142b48" stroke-width="6"/><polyline points="'+points.map(p=>p.join(',')).join(' ')+'" fill="none" stroke="#ff8f4d" stroke-width="3.5"/><circle cx="'+x+'" cy="'+y+'" r="6" stroke="#142b48" stroke-width="2" fill="white"/>'
 }
})()
window.checkReview=()=>{
 const card=main.querySelector('.history21'),land=card.querySelector('.model')
 const caption=card.querySelector('span').getBoundingClientRect()
 if(getComputedStyle(card).overflow!=='visible'||getComputedStyle(land).overflow!=='hidden'||getComputedStyle(land).borderRadius!=='28px'||caption.top-land.getBoundingClientRect().bottom!==12)throw Error('Keep History text clear of the land clip')
 for(const header of main.querySelectorAll('.landscape')){
   if(!header.querySelector('canvas')||header.querySelector('div').offsetTop<116)throw Error('Incomplete frost')
 }
 for(const a of main.querySelectorAll('article')){
   const inside=a.querySelector(':scope > .inside'),bar=a.querySelector('footer,nav,.compose')
   if(inside&&bar&&bar.offsetTop-inside.offsetTop-inside.offsetHeight<24)throw Error('Clearance '+a.className+' '+(bar.offsetTop-inside.offsetTop-inside.offsetHeight))
 }
}
