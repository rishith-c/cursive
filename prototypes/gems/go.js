sets.go=['before','live','summit','film','earned','share']
const reliefMap=(height,avatars=true)=>'<div class="model">'+terrain(height)+(avatars?[0,1,5].map((n,i)=>btn('friend',face(n),'marker m'+i,people[n])).join(''):'')+'</div>'
const attendance=()=>'<div class="crewline">'+portraits()+'Maya, Eli and you</div>'
view('before','road',244,'ticket','Drive to East Peak','Leave at 6:15 AM · 50 min by car',()=>
 tile('directions','walk','East Peak parking lot','16 mi · Park opens at 7 AM')+
 '<h2>Before you go</h2>'+toggleLine('Offline pack',true)+
 '<p>Low fog in the bay. Good chance of clearing it by sunrise.</p>'+btn('packing',icon('bag',18)+'Layers, headlamp and water','entry'),
 footer('directions','Directions','live','Start trip'))
view('live','mist',192,'before','Plank Walk Trail','12 minutes to sunrise',()=>reliefMap(244)+
 '<div class="progress"><strong>0.2 mi to go</strong><small>128 ft to climb</small></div><div class="slope"><i></i></div>'+attendance(),
 footer('summit','Finish trip','capture',icon('camera')+'Take photo'))
view('summit','fog',388,'live','You made it','East Peak · 2,571 ft · 7:26 AM',()=>
 btn('earned',patch+'<span><b>Mount Tamalpais</b><small>New patch · January 2</small></span>','award')+attendance(),
 footer('album','Photos','summary','See your trip'))
view('film','forest',192,'summary','Trip film','East Peak · From the trail to sunrise',()=>
 btn('fly',terrain(284)+'<span>'+icon('play',18)+'Play route preview</span>','flight captioned')+
 picks(['10 sec','15 sec','30 sec'],'pick',1)+toggleLine('Music',false),
 footer('album','Edit photos','share','Share film'))
view('earned','road',228,'passport','First light','Mount Tamalpais · Winter 2027',()=>
 btn('turn',patch,'patchView','Turn the patch')+
 '<p class="center">Earned at sunrise on East Peak<br>Saturday, January 2</p>',
 footer('passport','Passport','share','Share patch'))
view('share','ridge',176,'summary','Share your trip','Choose what your friends can see',()=>
 '<div class="postcard captioned">'+photo('rock')+patch+'<span><strong>East Peak</strong><small>0.62 mi · 204 ft up · 46 min</small><small>Found with Cursive</small></span></div>'+
 toggleLine('Hide the place'),
 footer('film','Trip film','sharePreview','Share card'))
view('summary','sun',232,'passport','East Peak','Saturday, January 2 · Sunrise crew',()=>
 reliefMap(220,false)+'<h2>0.62 mi · 204 ft up</h2><p>46 minutes on the trail together.</p>'+attendance(),footer('share','Share card','film','Make a film'))
view('album','hills',224,'summary','Shared album','East Peak · 6 photos',()=>'<div class="album">'+['rock','walk','gold','look','fog','road'].map(n=>btn('photos',photo(n),'','Open photo')).join('')+'</div>',footer('summary','Trip','film','Make film'))
gestures.share=p=>el(p,'input').onchange=e=>el(p,'.postcard strong').textContent=e.target.checked?'Sunrise crew':'East Peak'
events.turn=(p,b)=>b.classList.toggle('turned')
events.pick=(p,b)=>b.parentElement.querySelectorAll('button').forEach(t=>t.setAttribute('aria-pressed',t===b))
events.sharePreview=()=>notifyUser('Sharing preview · Nothing sent.')
events.capture=()=>notifyUser('Camera preview · No photo taken.')
