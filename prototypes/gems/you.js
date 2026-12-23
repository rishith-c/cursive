sets.you=['passport','friendsMap','friend','saved','settings','skins']
const corner=(to,s,n)=>btn(to,icon(s),'symbol chat',n)
view('passport','trail',212,'','Leo Ortiz','@leo · San Francisco',()=>
 '<header><h2>Passport</h2>'+btn('edit','Edit profile','quiet')+'</header>'+
 btn('earned',patch+'<span><b>First light</b><small>East Peak · Jan 2</small></span>','award')+
 '<header><h2>Field log</h2>'+btn('friendsMap','Friends map','quiet')+'</header>'+
 entry('summary','East Peak','Saturday · With Maya and Eli','walk')+entry('saved','Saved places','4 spots to try next','coast'),navBar('You'),corner('settings','tune','Settings'))
view('friendsMap','road',200,'passport','Friends map','Places your friends shared',()=>reliefMap(252)+
 '<div class="who">'+face(0)+'<div><b>Maya Chen</b><small>East Peak · Saturday morning</small></div></div>',
 footer('friend','Maya’s trip','place','Open place'))
view('friend','bridge',204,'friendsMap','Maya Chen','@maya · 4 places in common',()=>
 '<header class="who">'+face(0)+'<h2>Recent trips</h2></header>'+tile('story','fog','Above the clouds','East Peak · Jan 2')+
 entry('summary','Marin hills','Dec 12 · With Eli','hills')+entry('summary','Coastal overlook','Nov 28 · With Nora','trail'),
 footer('friendsMap','Friends map','invite','Plan together'))
gestures.friend=p=>p.dataset.lift=246
view('saved','forest',188,'passport','Saved places','Choose where to watch the sky',()=>
 '<div class="wall">'+[['walk','East Peak'],['bridge','Headlands'],['grove','Redwoods'],['coast','Marin coast']].map(([pic,n],i)=>'<div>'+btn('place',photo(pic),'',n)+toggleLine(n,i===0)+'</div>').join('')+'</div>',footer('map','Map','alerts','Sky alerts'))
view('settings','mist',168,'passport','Settings','Leo Ortiz · @leo',()=>
 entry('edit','Account','Name, email and photo')+
 toggleLine('Plan notifications',true)+toggleLine('Share live location')+entry('privacy','Trip visibility','Friends only')+
 entry('units','Distances','Miles')+entry('skins','Terrain styles','Sage')+
 entry('pay','Subscription','Free · One plan per week')+entry('restore','Restore purchases','Check your Apple Account')+
 entry('credit','Photo credits','Photographers and licences')+entry('terms','Terms and privacy','Your data and your rights')+entry('deletePreview','Delete account','Review account deletion'))
gestures.settings=p=>el(p,'section').classList.add('scroll')
view('skins','mist',212,'settings','Terrain styles','Preview your route in a new season',()=>reliefMap(236,false)+picks(['Sage','Clay','Navy','Night'],'skin',2)+'<p class="center">Sage is free. Pro includes every style and new ones each season.</p>',footer('settings','Back','pay','See Pro'))

events.skin=(p,b)=>{events.pick(p,b);p.dataset.skin=b.textContent;drawTerrain(el(p,'.land canvas'))}
events.units=(p,b)=>{el(b,'small').textContent=el(b,'small').textContent==='Miles'?'Kilometres':'Miles'}
events.privacy=(p,b)=>{el(b,'small').textContent=el(b,'small').textContent==='Friends only'?'Only me':'Friends only'}
