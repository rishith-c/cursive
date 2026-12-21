// A9 and A10 are local previews. No Instagram requests or real invitations.
const reelSpots=[
 ['East Peak','16 mi','gold','Saturday','7:26 AM'],
 ['Muir Woods','12 mi','grove','Sunday','9:00 AM'],
 ['Stinson Beach','23 mi','coast','Friday','4:40 PM'],
 ['Muir Beach','17 mi','trail','Thursday','4:35 PM']
]
const sampleSaves=[0,2,1]
const fromReel=new Set([0,1])
const reelBoards={
 reel:[['place','Approved white'],['matches','Compact list'],['swipe','Photo carousel'],['floating','Floating card'],
       ['finding','Finding the place'],['manual','No match'],['reelSaved','Saved'],['reelEmpty','Empty Saved']],
 qr:[['ticket','Approved ticket'],['ticket','Scan to join']]
}
function reviewSheets(set){
 main.className='review '+set
 reelBoards[set].forEach(([id,label],n)=>{
   const frame=document.createElement('figure')
   const caption=document.createElement('figcaption')
   caption.textContent=n+'\u2002'+label
   mount(id,null)
   const phone=main.lastElementChild
   // Only the historical A10 baseline retains the superseded caption.
   if(set==='qr'&&n===0){
     const code=el(phone,'.stub>img')
     code.src='invite.svg'
     code.alt='Previous ticket illustration'
     el(phone,'.stub small').textContent='Join with TAM-72'
   }
   frame.append(caption,phone)
   main.append(frame)
 })
}
const reelSheet=content=>'<div class="reelStand" aria-hidden="true">'+icon('play',56)+'</div><div class="reelSheet" role="dialog" aria-label="Save from a Reel">'+content+'</div>'
const closeReel=()=>btn('dismissReel',icon('x',20),'dismiss','Close')
const saveLink=()=>btn('linkOnly','Save the link only','quiet')
const alternatives=()=>'<div class="alternatives">'+btn('manual','None of these','quiet')+saveLink()+'</div>'
function reelPick(i){
 const [title,distance,pic]=reelSpots[i]
 return btn('pickReel',photo(pic)+'<span><b>'+title+'</b><small>'+distance+' away</small></span>'+icon('save',20),'pick','Save '+title+', '+distance+' away').replace('type="button"','type="button" data-id="'+i+'"')
}
const reelHeading=()=>closeReel()+'<h2>Which place is it?</h2><p>Tap a place to save it in Cursive.</p>'
const choicesReel=()=>'<div class="matchesList">'+[0,1,2].map(reelPick).join('')+'</div>'
views.matches=()=>reelSheet(reelHeading()+choicesReel()+alternatives())
views.swipe=()=>reelSheet(reelHeading()+'<div class="slides">'+choicesReel()+'</div><div class="slideIndex" aria-live="polite">1 of 3</div>'+alternatives())
views.floating=()=>reelSheet(reelHeading()+choicesReel()+alternatives())
views.finding=()=>reelSheet(closeReel()+'<h2>Finding the place…</h2><p role="status">Checking the Reel for a place name.</p><div class="looking"></div>')
// A keyboard stand-in only on the static comparison. Phones use their own keyboard.
function sampleKeyboard(){
 return '<div class="keypad" aria-hidden="true">'+['qwertyuiop','asdfghjkl','⇧zxcvbnm⌫'].map(s=>'<div>'+Array.from(s,l=>'<span>'+l+'</span>').join('')+'</div>').join('')+'<div><span>123</span><span>space</span><span>return</span></div></div>'
}
views.manual=()=>reelSheet(closeReel()+'<h2>What’s the place?</h2><p>We couldn’t find it in the Reel.</p>'+
 '<label class="placeField">'+icon('search',20)+'<input type="text" aria-label="Place name" autocomplete="off" placeholder="Search for a place" value="'+(board?'Muir':'')+'">'+btn('clearPlace',icon('x',16),'','Clear search')+'</label>'+
 '<div class="suggest" aria-live="polite"></div>'+saveLink()+(board?sampleKeyboard():''))
function mountReel(p,id){
 p.classList.add('extension')
 if(id==='finding'&&!board)setTimeout(()=>{if(p.isConnected)show('matches')},1600)
 if(id==='swipe'){
   const list=el(p,'.matchesList')
   list.onscroll=()=>el(p,'.slideIndex').textContent=1+Math.round(list.scrollLeft/(list.firstElementChild.offsetWidth+12))+' of 3'
 }
 if(id!=='manual')return
 const field=el(p,'input')
 field.oninput=()=>{
   const q=field.value.trim().toLowerCase()
   el(p,'[data-do=clearPlace]').hidden=!q
   const found=reelSpots.map((s,i)=>i).filter(i=>reelSpots[i][0].toLowerCase().includes(q)).slice(0,3)
   el(p,'.suggest').innerHTML=q?(found.map(reelPick).join('')||'<p>No matches. Try another name.</p>'):''
 }
 field.oninput()
 if(!board)field.focus()
}
events.clearPlace=p=>{
 const field=el(p,'input')
 field.value='';field.oninput();field.focus()
}
events.dismissReel=p=>{el(p,'.reelSheet').hidden=true;p.classList.add('dismissed')}
function finishReel(p,text){
 el(p,'.reelSheet').innerHTML='<h2 role="status">'+text+'</h2>'+btn('dismissReel','Done','filled')
}
events.pickReel=(p,b)=>{
 const i=Number(b.dataset.id)
 fromReel.add(i)
 if(!sampleSaves.includes(i))sampleSaves.unshift(i)
 finishReel(p,reelSpots[i][0]+' saved')
}
events.linkOnly=p=>finishReel(p,'Link saved')
events.openSource=()=>notifyUser('Preview only · Opens the original Reel.')
function savedSpot(i){
 const [title,,pic,day,hour]=reelSpots[i]
 const origin=fromReel.has(i)?btn('openSource','From a Reel<span aria-hidden="true">↗</span>','origin'):''
 return '<div class="savedSpot">'+photo(pic)+'<div><b>'+title+'</b><small>'+day+' at '+hour+'</small><div>'+btn('sky','Plan it','quiet','Plan a visit to '+title)+origin+'</div></div></div>'
}
view('reelSaved','walk',244,'discover','Saved','Best times to go this week',()=>sampleSaves.map(savedSpot).join(''))
view('reelEmpty','walk',348,'discover','Saved','',()=>'<h2>Save a place from Instagram</h2><p>Share a Reel, tap Cursive.</p>',action('discover','Explore nearby'))
