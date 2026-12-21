sets.plans=['plans','ticket','chat','packing','vote']
view('plans','bridge',216,'','Plans','Your next trip is in 12 hours',()=>
 tile('ticket','fog','Sunrise at East Peak','Tomorrow · Leave at 6:15 AM')+
 '<header><h2>Coming up</h2>'+btn('discover','New plan','quiet')+'</header>'+
 entry('ticket','Marin Headlands','Jan 9 · Sunset with Maya','bridge')+
 '<h2>Past trips</h2>'+entry('summary','Mount Tam woods','Dec 19 · With Eli and Nora','grove'),navBar('Plans'))
gestures.plans=p=>p.dataset.lift='256'
view('chat','forest',196,'ticket','Sunrise crew','East Peak · Saturday, Jan 2',()=>
 btn('ticket',icon('calendar')+'Meet at 6:15 AM'+portraits(),'pinPlan')+
 '<div class="thread">'+
 [[0,'Can we leave a little earlier? I want time to set up the camera.'],[1,'How about 6:15?'],[5,'6:15 works for me. I’ll bring water.']].map(([i,t])=>'<div class="message m'+i+'">'+face(i)+'<div><b>'+people[i].split(' ')[0]+'</b>'+t+'</div></div>').join('')+
 '</div><div class="tools">'+['Vote','Packing'].map(n=>btn(n.toLowerCase(),n,'quiet')).join('')+'</div>',
 '<footer><input aria-label="Message" placeholder="Message the crew">'+btn('post',icon('send'),'symbol','Send message')+'</footer>')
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
