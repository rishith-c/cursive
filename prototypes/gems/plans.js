sets.plans=['plans','ticket','chat','seats','packing','vote']
view('plans','bridge',216,'','Plans','Your next trip is in 12 hours',()=>
 tile('ticket','fog','Sunrise at East Peak','Tomorrow · Leave at 6:15 AM')+
 '<header><h2>Coming up</h2>'+btn('discover','New plan','quiet')+'</header>'+
 entry('ticket','Marin Headlands','Jan 9 · Sunset with Maya','bridge')+
 '<h2>Past trips</h2>'+entry('summary','Mount Tam woods','Dec 19 · With Eli and Nora','grove'),navBar('Plans'))
gestures.plans=p=>p.dataset.lift='256'
view('chat','forest',196,'ticket','Sunrise crew','East Peak · Saturday, Jan 2',()=>
 btn('ticket',icon('calendar')+'Meet at 6:15 AM'+portraits(),'pinPlan')+
 '<div class="thread">'+
 [[0,'Can we leave a little earlier? I want time to set up the camera.'],[1,'I can drive. Two seats left.'],[5,'6:15 works for me. I’ll bring water.']].map(([i,t])=>'<div class="message m'+i+'">'+face(i)+'<div><b>'+people[i].split(' ')[0]+'</b>'+t+'</div></div>').join('')+
 '</div><div class="tools">'+['Vote','Seats','Packing'].map(n=>btn(n.toLowerCase(),n,'quiet')).join('')+'</div>',
 '<footer><input aria-label="Message" placeholder="Message the crew">'+btn('post',icon('send'),'symbol','Send message')+'</footer>')
const carDrawing=`<svg viewBox="0 0 224 286" aria-hidden="true"><g stroke="#142b48" stroke-width="2" stroke-linejoin="round">
 <path fill="#f9fcff94" d="M26 87L35 34Q38 6 112 6T189 34L198 87V245Q196 278 160 280H64Q28 278 26 245Z"/>
 <path fill="#56789980" d="M48 34Q112 12 176 34L166 63Q112 50 58 63Z M58 238Q112 247 166 238L176 260Q112 274 48 260Z"/>
 <path fill="#142b48" d="M26 74Q6 73 6 90L26 86ZM198 74Q218 73 218 90L198 86Z"/>
 <path fill="none" d="M112 74V224M36 151H188M37 92V206M187 92V206"/>
 </g></svg>`
view('seats','road',204,'chat','Ride together','San Francisco · Saturday at 6:15 AM',()=>
 '<header><h2>Eli’s car</h2><small>2 seats open</small></header><div class="car">'+carDrawing+
 [1,0,null,null].map(i=>i===null?btn('seat',icon('plus')+'Open','seat free'):btn('friend',face(i)+(i?'Eli · Driver':'Maya'),'seat')).join('')+
 '</div><p class="center">Choose an open seat for the drive up.</p>',footer('chat','Plan chat','seated','Save seat'))
const things=[['Water',5],['Headlamp',null],['Snacks',1],['Blanket',0],['Camera',null],['Extra layers',null]]
view('packing','trail',248,'chat','Who brings what?','East Peak · Tap an item to claim it',()=>
 things.map(([n,i])=>btn('claim','<b>'+n+'</b><span>'+(i===null?'Claim '+icon('plus',18):(i===5?'You':people[i].split(' ')[0])+face(i))+'</span>','claim')).join(''),
 footer('chat','Plan chat','addItem','Add item'))
const votes=[['Fri, Jan 1','Fair',1],['Sat, Jan 2','Good',3],['Sun, Jan 3','Poor',2]]
view('vote','hills',264,'chat','Pick a day','Which morning works for you?',()=>
 votes.map(([date,chance,n],i)=>btn('voteDay','<b>'+date+'</b><span>'+chance+' chance above the fog</span><div class="track"><i style="width:'+n*25+'%"></i></div><em>'+n+(n===1?' vote':' votes')+'</em>','ballot').replace('type="button"','aria-pressed="'+(i===1)+'"')).join('')+
 '<small>Voting closes Thursday at 6 PM.</small>',footer('chat','Plan chat','chat','Save vote'))
events.voteDay=(p,b)=>{
 p.querySelectorAll('.ballot').forEach((el,i)=>{
   const n=votes[i][2]-(i===1?1:0)+(el===b?1:0)
   el.setAttribute('aria-pressed',el===b)
   el.querySelector('i').style.width=n*25+'%'
   el.querySelector('em').textContent=n+(n===1?' vote':' votes')
 })
}
events.seat=(p,b)=>{
 p.querySelectorAll('.free').forEach(a=>a.innerHTML=a===b?face(5)+'You':icon('plus')+'Open')
 el(p,'header small').textContent='1 seat open'
}
events.seated=p=>p.querySelector('.free img')?show('chat'):notifyUser('Choose an open seat first.')
events.claim=(p,b)=>{
 const who=el(b,'span')
 if(!who.querySelector('img'))who.innerHTML='You'+face(5)
 else if(who.textContent==='You')who.innerHTML='Claim'+icon('plus',18)
 else notifyUser(who.textContent+' has this one.')
}
events.addItem=p=>{
 const box=document.createElement('input')
 box.placeholder='Add a packing item'
 box.setAttribute('aria-label',box.placeholder)
 el(p,'section').append(box);box.focus()
 box.onkeydown=e=>{
  if(e.key==='Enter'&&box.value.trim()){
   const item=p.querySelector('.claim').cloneNode(true)
   el(item,'b').textContent=box.value.trim()
   el(item,'span').innerHTML='Claim'+icon('plus',18)
   box.replaceWith(item)
  }
 }
}
events.post=p=>{
 const field=el(p,'input')
 if(!field.value.trim())return
 const msg=el(p,'.m5').cloneNode(true)
 el(msg,'div').lastChild.textContent=field.value
 el(p,'.thread').append(msg);field.value=''
 msg.scrollIntoView({block:'nearest'})
}
