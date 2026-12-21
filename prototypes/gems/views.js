const names=['Maya','Eli','Nora','Max','Ada','Leo']
const face=i=>photo('person'+i,'face')
const faces=(n=3)=>'<div class="faces">'+names.slice(0,n).map((_,i)=>face(i)).join('')+'</div>'
const rings=()=>'<div class="rings">'+names.map((name,i)=>btn('story',face(i)+name)).join('')+'</div>'
const go=(to,label,other='',alt='')=>actionBar(other?btn(other,alt,'quiet'):'',btn(to,label,'primary'))
const action=(to,glyph,title,subtitle='')=>btn(to,icon(glyph)+'<span>'+title+(subtitle?'<small>'+subtitle+'</small>':'')+'</span>'+icon('next',16),'line')
const toggle=(title,on=false)=>btn('toggle',title+'<i></i>','toggle'+(on?' on':''))
const field=(label,placeholder,type='text')=>`<label class="field">${label}<input type="${type}" placeholder="${placeholder}"></label>`
const plate=(pic,title,caption,to='detail')=>btn(to,photo(pic)+'<span><b>'+title+'</b><small>'+caption+'</small></span>','plate')
const choices=(items,selected=0,action='select')=>'<div class="options">'+items.map((item,i)=>btn(action,item,i===selected?'active':'')).join('')+'</div>'
const groups={
 discover:['discover','results','detail','photos','kit','map','saved','none'],
 plan:['builder','ticket','invite','chat','plans','guest','vote','cars','packing'],
 go:['before','live','summit','summary','film','share','album','crew'],
 you:['profile','passport','friends','friend','friendsMap','story','year','emptyTrips'],
 start:['welcome','signIn','setup','location','find','code'],
 money:['pay','limit','settings','alerts','loading','empty','offline','denied','weather','error','emptyFriends','emptyPlans'],
 share:['share','stub','fabric','numbers','poster','film']
}
const chance=['Good','Fair','Poor']
const request='A peak above the clouds for my Insta'
const dial=()=>`<div class="dial" role="slider" aria-label="Sky Dial, time of day" tabindex="0" aria-valuemin="0" aria-valuemax="1439" aria-valuenow="446">
 <svg viewBox="0 0 280 280">${Array.from({length:120},(_,i)=>`<path transform="rotate(${i*3} 140 140)" d="M140 8v${i%5?9:18}" stroke="${i>=32&&i<=43||i>=79&&i<=87?'#d6973e':'#2d4a3e'}" stroke-width="${i%5?1.2:2.5}" opacity="${i%5?.58:1}"/>`).join('')}
 <g fill="#384438" font-size="12" text-anchor="middle"><text x="140" y="44">12 am</text><text x="240" y="145">6</text><text x="140" y="244">12 pm</text><text x="40" y="145">6</text></g>
 <g class="needle" transform="rotate(111.5 140 140)"><circle cx="140" cy="16" r="10" fill="#244633" stroke="white" stroke-width="3"/></g></svg>
 <div><small>Sunrise</small><strong>7:26 AM</strong><span>Good chance</span></div></div>`
const people=(n=4)=>names.slice(0,n).map((name,i)=>btn('choose',face(i)+name+'<i></i>','person'+(i<2?' picked':''))).join('')
const slots=[['6:15','Leave San Francisco','50 min drive · East Peak lot'],['7:05','Park and start Plank Walk','0.3 mi · 200 ft climb · Rocky'],['7:20','Face east by the lookout','Sunrise at 7:26 AM'],['8:00','Back at the car','Coffee in Mill Valley']]
const itinerary=()=>'<div class="timeline">'+slots.map(([time,title,note])=>`<div><time>${time}</time><i></i><div><b>${title}</b><small>${note}</small></div></div>`).join('')+'</div>'
function page(id,pic,height,back,title,sub,body,foot='',right=''){
 pages[id]=[pic,height,back,'',()=>`<div class="title">${heading(title,sub)}</div>${right?'<div class="corner">'+right+'</div>':''}<section>${body()}</section>${foot}`]
}
const standard=pages.detail[4]
pages.detail[4]=()=>standard().replace('data-do="credit"','data-do="photos"').replace('</section>',''+'</section>').replace('<h2>Above the bay</h2>','<header><h2>Above the bay</h2>'+faces(2)+'</header>').replace('On a clear day you can see all the way to Mount Diablo from the lookout.','Good chance of low fog below East Peak. On clear days, look east for Mount Diablo.')
page('results','ridge',300,'discover',request,'Near San Francisco',()=>[['walk','Mount Tamalpais','East Peak rises to 2,571 ft.'],['bridge','Marin Headlands','A lower view over the bridge.'],['hills','Marin hills','Grassy ridges above the coast.']].map(([p,title,why],i)=>btn('detail',photo(p)+'<span><b>'+title+'</b><small>'+why+'</small><small class="chance c'+i+'">'+chance[i]+' chance</small></span>','result')).join(''),go('detail','Top pick','kit','Filters'))
page('builder','gold',320,'detail','Sky Dial','East Peak · Above the clouds',()=>choices(['Fri 1','Sat 2','Sun 3'],1,'day')+dial()+'<small class="center">Golden hour 7:26–8:04 AM · Sunset 5:03 PM</small>'+action('cars','car','Meet in San Francisco','Maya’s car · 2 seats left')+action('invite','people','You, Maya and Eli'),go('create','Make plan','vote','Vote'))
page('ticket','mist',264,'builder','East Peak','Saturday, Jan 2 · Good sky chance',()=>`<div class="paper">${btn('flight',terrain(152)+'<span>'+icon('play',16)+' Fly the route</span>','flight')}${itinerary()}<div class="stubline">${btn('chat',faces()+'3 in · Plan chat')}<small>Join with TAM-72</small>${btn('guest','<img src="invite.svg" alt="Join code">')}</div><div class="links">${btn('packing',icon('bag',17)+'Pack')}${btn('cars',icon('car',17)+'Seats')}${btn('vote',icon('sun',17)+'Vote')}</div>${action('chat','chat','Message everyone')}${action('calendar','calendar','Add to Calendar')}</div>`,go('invite','Invite friends','before','Go'))
page('invite','grove',308,'ticket','Who’s in?','East Peak · Sat, Jan 2',()=>`<div class="miniTicket">${photo('look')}<span>Sunrise on Mount Tam<small>Leave at 6:15 AM</small></span>${icon('sun')}</div><header><h2>Friends</h2>${btn('crew','Crews')}</header>${people()}${action('guest','chat','Messages')}${action('copy','share','Copy invite link')}`,go('send','Send invites','find','Add'))
page('photos','look',852,'detail','Mount Tamalpais','Kevin Wolf · Unsplash',()=>'',go('detail','Close','credit','1 of 4'))
page('kit','coast',284,'discover','Filters','Around San Francisco',()=>`<label>Within <output>20 mi</output><div class="radius">${terrain(100)}<i></i></div><input type="range" min="0" max="50" step="5" value="20" aria-label="Distance"></label><b>Effort</b>${choices(['Easy','Moderate','Hard'].map((e,i)=>icon('peak',16+i*4)+e))}<b>Kind of place</b><div class="kinds">${['Peaks','Coast','Forest'].map((n,i)=>btn('filter',photo(['mist','trail','grove'][i])+n)).join('')}</div>`,go('results','Show places','reset','Reset'))
function mapView(friends){
 return ()=>terrain(332,true)+`<div class="mapcard">${plate('walk','Mount Tamalpais',friends?'Maya and Eli · Saturday':'East Peak · 16 mi')}${faces()}</div>`
}
page('map','road',248,'discover','Nearby','Places your friends have been',mapView(false),go('detail','Open place','saved','Saved'))
page('saved','hills',272,'discover','Saved','Sky alerts for your favorite spots',()=>['Mount Tamalpais','Marin Headlands','Marin hills','Mount Tam woods'].map((n,i)=>'<div>'+plate(['walk','bridge','hills','grove'][i],n,'')+toggle('Sky alert',i===0)+'</div>').join(''),go('detail','Open place','alerts','Edit alerts'))
page('none','coast',460,'results','No match nearby','Above the clouds · This weekend',()=>'<h2>Try a little farther out</h2><p>None of the peaks within 20 miles look likely to clear the fog. Try 40 miles or choose another day.</p>',go('kit','Widen distance','discover','New search'))
page('chat','mist',260,'ticket','Sunrise crew','East Peak · Sat, Jan 2',()=>action('ticket','calendar','Meet at 6:15 AM','View live ticket')+`<p class="bubble">${face(0)}<span>Fog tomorrow. Bring a layer and meet at 6:15?</span></p>${action('vote','sun','Saturday leads · 3 votes')}${action('cars','car','2 seats left in Maya’s car')}${action('packing','bag','Who’s bringing what?')}<p class="bubble">${face(1)}<span>I’ll bring snacks!</span></p><p class="reply">See you at 6:15.</p>`,actionBar(ask('Message the crew')))
page('plans','sun',312,'discover','Plans','Next up in 12 hours',()=>plate('fog','Sunrise at East Peak','Saturday · Leave at 6:15 AM','ticket')+action('ticket','calendar','Marin Headlands','Next Sunday')+'<h2>Past trips</h2>'+plate('coast','A day by the water','December 19','summary'),tabbar)
page('guest','fog',432,'ticket','East Peak','Maya invited you for sunrise',()=>`<h2>Saturday, January 2</h2><p>Meet in San Francisco at 6:15 AM. We’ll drive 50 minutes and walk the last 0.3 miles.</p><div class="attend">${faces()}Maya and two others are in</div>${choices(['In','Maybe','Can’t'],0,'rsvp')}`,go('join','I’m in','copy','Share link'))
page('vote','hills',332,'chat','Pick a day','Above the clouds at sunrise',()=>['Fri, Jan 1','Sat, Jan 2','Sun, Jan 3'].map((n,i)=>btn('ballot',`<span>${n} · 7:26 AM<small>${['Fair chance','Good chance · Best sky','Poor chance'][i]}</small></span><b>${[1,3,0][i]} vote${i===0?'':'s'}</b><i style="--votes:${[28,75,1][i]}%"></i>`,'ballot')).join('')+'<div class="attend">'+faces()+'4 friends voted</div>',go('builder','Vote','ticket','View plan'))
page('cars','road',296,'ticket','Cars and seats','San Francisco · 6:15 AM',()=>`<h2>Maya’s car</h2><p>Two seats left. Tap a seat to join.</p><div class="seats"><svg viewBox="0 0 210 260"><path d="M26 86Q14 80 8 89L26 98M184 86Q196 80 202 89L184 98M28 66Q29 12 60 10Q105 0 150 10Q181 12 182 66L183 210Q184 248 156 250Q105 256 54 250Q26 248 27 210Z" fill="#d5e0d9" stroke="#85998c"/><path d="M38 43Q105 18 172 43L162 66Q105 54 48 66ZM42 223Q105 231 168 223L165 239Q105 247 45 239Z" fill="#849b90"/></svg>${[0,1,2,3].map(i=>btn('seat',i<2?face(i)+names[i]:icon('plus')+'Available')).join('')}</div>${action('offer','car','Offer a ride')}`,go('seat','Take a seat','ticket','Ticket'))
page('packing','trail',340,'ticket','Who brings what?','One shared list for Saturday',()=>['Headlamp','Snacks','Blanket','Speaker','Water'].map((n,i)=>btn('claim',n+(i<2?face(i):'<small>Claim</small>'),'claim')).join('')+action('add','plus','Add an item'),go('claim','Claim an item','ticket','Ticket'))
const relief=(h=332,f=false)=>terrain(h,f)
const tab=()=>'<div class="attend">'+faces()+'Maya, Eli and you</div>'
const checkList=()=>['Warm layer','Water','Headlamp'].map((n,i)=>btn('check',icon(i?'plus':'check')+n,'line')).join('')
page('before','road',320,'ticket','Before you go','Low fog · Good chance above the clouds',()=>action('maps','location','Directions in Apple Maps','East Peak parking · 50 min drive')+checkList()+toggle('Download for offline')+toggle('Share until trip ends'),go('start','Start trip','ticket','Ticket'))
page('live','mist',248,'before','East Peak','Maya is 10 minutes from the lot',()=>relief(316,true)+'<svg class="skyline" viewBox="0 0 345 48"><path pathLength="1" d="M0 44L18 38 39 41 76 25 103 28 125 21 155 24 178 16 210 20 254 10 270 18 310 6 345 4"/></svg><div class="metrics"><div><strong>84 ft</strong>Climb left</div><div><strong>6 min</strong>To summit</div></div><div class="readout">0.18 mi · 12 min to sunrise</div>',go('camera','Take photo','finish','Hold to end'))
page('summit','rock',440,'live','You made it','East Peak · 2,571 ft',()=>patch+'<h2>Sunrise crew</h2><p>Maya · Eli · You</p>',go('summary','See your trip','album','Photos'))
page('summary','ridge',284,'discover','East Peak','Saturday, January 2',()=>btn('turn',relief(208)+patch+'<b>0.62 mi · 204 ft up · 46 min</b>','post')+tab()+btn('album',['walk','gold','mist'].map(n=>photo(n)).join(''),'strip','Shared album'),go('film','Make film','share','Share'))
page('album','gold',316,'summary','Shared album','East Peak · 3 people',()=>['rock','walk','gold','road','look','ridge'].map(n=>btn('photos',photo(n),'tile','Trip photo')).join(''),go('addPhoto','Add photos','film','Film'))
page('crew','bridge',316,'invite','Sunrise crew','4 trips together',()=>people(3)+action('ticket','calendar','East Peak · January 2')+action('album','camera','Shared album')+action('passport','peak','Crew patch'),go('invite','Invite crew','chat','Chat'))
const formatNames=['Postcard','Ticket stub','Patch on fabric','Numbers','Invite','Trip film']
const formats=['share','stub','fabric','numbers','poster','film']
function shareCard(kind){
 let i=formats.indexOf(kind)
 return `<div class="storycard">${i===5?relief(388):photo(['look','mist','grove','road','fog'][i])}
 <div class="cardcopy">${i===5?'<div class="snap">'+photo('gold')+photo('walk')+'</div>':''}
 ${i===4?'':patch}<h2 class="placename">${i===4?'Sunrise at East Peak':'East Peak'}</h2>
 <b>${['Maya, Eli and you','Sat, Jan 2 · Admit one','Sunrise crew','0.62 mi · 204 ft','Saturday. Who’s in?','0.62 mi · 46 min'][i]}</b>
 <small>${i===4?'Join the plan ↗':'Found with Cursive'}</small></div></div>`
}
formats.forEach((kind,i)=>page(kind,['walk','road','grove','hills','mist','gold'][i],256,'summary',formatNames[i],i===5?'Shared album · 3 people':'Swipe to change style',()=>shareCard(kind)+(i===5?choices(['12 sec','20 sec','Music off']):toggle('Hide the place')),go('export',i===5?'Share to Stories':'Share','summary','Back')))
const collection=()=>'<div class="collection">'+btn('passport',patch)+btn('passport',patch)+btn('passport',patch)+'</div>'
page('profile','trail',328,'discover','Jamie Park','@jamie · San Francisco',()=>'<header><h2>Passport</h2>'+btn('edit','Edit profile')+'</header>'+collection()+action('year','peak','12 trips · 8 places')+action('friends','people','Friends')+action('friendsMap','map','Places I’ve been')+action('settings','tune','Settings'),tabbar,btn('edit',face(5),'','Profile photo'))
page('passport','fog',288,'profile','Mount Tam','East Peak · January 2',()=>patch+'<h2>Winter 2027</h2>'+tab(),go('fabric','Share','profile','Passport'))
page('friends','trail',304,'profile','Friends','6 people · 1 request',()=>action('find','plus','Ada sent you a request')+rings()+action('friendsMap','map','Friends map')+action('crew','people','Sunrise crew')+action('story','camera','Maya visited East Peak'),go('find','Add friend','copy','Copy link'))
page('friend','bridge',324,'friendsMap','Maya Chen','@maya · 4 places in common',()=>face(0)+collection()+plate('walk','East Peak','January 2','story'),go('builder','Plan together','chat','Chat'))
page('friendsMap','hills',264,'friends','Friends map','Trips your friends shared',mapView(true),go('detail','Open place','friend','Maya’s trip'))
page('story','walk',852,'friends','Maya’s sunrise','East Peak · January 2',()=>patch+btn('friendsMap',icon('map')+'View route','storymap'),go('builder','Plan this','friend','Profile'))
page('year','ridge',372,'profile','Your year','2027 · 12 outings',()=>'<h2>8 places · 4,280 ft climbed</h2>'+collection()+tab()+action('album','camera','Your year in photos'),go('share','Share','profile','Profile'))
page('welcome','forest',852,'','Say the view','1 of 3 · Swipe to explore',()=>'',go('signIn','Get started'))
page('signIn','coast',432,'welcome','Sign in','We’ll email you a six-digit code.',()=>field('Email address','you@example.com','email')+'<p>Your email stays private.</p>',go('code','Continue'))
page('code','trail',424,'signIn','Check your email','Enter the six digits we sent you.',()=>field('Verification code','000000','tel')+btn('resend','Send another code'),go('setup','Verify'))
page('setup','hills',300,'signIn','Your profile','How friends will find you',()=>btn('addPhoto',face(5)+'Change photo')+field('Name','Jamie Park')+field('Handle','@jamie')+'<small id="handle">Choose a unique handle.</small>',go('location','Done'))
page('location','coast',292,'setup','Around you','San Francisco Bay Area',()=>relief(220)+'<p>Your location helps find nearby places and estimate drive times. You decide when to share it with friends.</p>',go('find','Use my location','find','Skip'))
page('find','bridge',312,'location','Find friends','Bring someone along',()=>ask('Search by @handle')+action('contacts','people','Find in contacts','Optional')+action('copy','share','Copy invite link')+people(2),go('discover','Send invite','discover','Skip'))
page('limit','mist',440,'discover','One plan this week','Your free plan resets Monday.',()=>'<h2>Want to plan another?</h2><p>Pro includes unlimited plans and groups of any size. Your existing ticket stays available.</p>',go('pay','See Pro','plans','My plans'))
page('settings','road',252,'profile','Settings','Jamie Park · @jamie',()=>action('edit','people','Account')+action('alerts','sun','Notifications')+choices(['Miles','Kilometers'])+action('privacy','save','Trips · Friends only')+toggle('Live location')+toggle('Sound effects')+action('pay','calendar','Subscription')+action('legal','restore','Restore purchases')+action('credit','camera','Credits')+action('legal','save','Terms and privacy')+action('delete','x','Delete account'))
page('alerts','mist',356,'settings','Sky alerts','When the peak could clear the clouds',()=>toggle('East Peak',true)+toggle('Marin Headlands')+'<h2>Tell me before</h2>'+choices(['1 hour','6 hours','1 day'],1)+action('saved','save','Saved places'),go('settings','Save'))
const states=[
 ['loading','ridge','Finding places','Checking the sky near you.','Cancel','discover'],
 ['empty','trail','Nothing saved yet','Save a place to find it here.','Discover','discover'],
 ['offline','grove','You’re offline','Your downloaded trips are still here.','My plans','plans'],
 ['denied','hills','Location is off','Choose an area or enable location.','Choose area','location'],
 ['weather','coast','Sky unavailable','We can’t estimate the cloud layer yet.','Retry','builder'],
 ['error','road','Couldn’t load the trip','Your changes are on this phone.','Retry','ticket'],
 ['emptyFriends','gold','No friends yet','Invite someone to your first outing.','Find friends','find'],
 ['emptyPlans','mist','No plans yet','Start with a view you’d like to see.','Discover','discover'],
 ['emptyTrips','walk','No trips yet','Your first patch is one outing away.','Find a place','discover']
]
const hints={
 loading:()=>'<div class="placeholder"></div><p>Looking for peaks within 20 miles.</p>',
 empty:()=>plate('fog','Today’s gem','Save East Peak for later.'),
 offline:()=>plate('gold','Downloaded · East Peak','Saturday, Jan 2 · 6:15 AM','ticket'),
 denied:()=>choices(['SF','Marin','Oakland'])+'<p>Use the center of this area for nearby suggestions.</p>',
 weather:()=>action('ticket','calendar','Keep your planned time','Saturday · 7:26 AM')+action('alerts','sun','Notify me when the sky updates'),
 error:()=>action('plans','calendar','View saved plans','Last synced at 8:40 AM')+action('offline','map','Open offline packs'),
 emptyFriends:()=>ask('@handle')+action('copy','share','Copy invite link')+action('contacts','people','Use contacts'),
 emptyPlans:()=>['Above the clouds','A quiet beach','A peak for sunset'].map((name,i)=>action('results',['cloud','wave','sun'][i],name)).join(''),
 emptyTrips:()=>'<div class="teaser">'+patch+'<span>Winter collection<small>Check in at East Peak to earn this patch.</small></span></div>'
}
states.forEach(([id,p,t,n,a,k])=>page(id,p,432,'discover',t,n,hints[id],go(k,a)))
page('relief','mist',468,'discover','Mount Tamalpais','East Peak · 2,571 ft',()=>'<h2>Above the clouds</h2><p>The summit may rise above the fog on Saturday morning.</p>'+action('photos','peak','Plank Walk · 0.3 mi','Rocky near the top'),go('builder','Plan it','maps','Directions'))
groups.terrain=['relief','ticket','live','friendsMap','summary','film','passport','builder','guest']
groups.skins=Object.keys(styles)
groups.dial=['morning','sunrise','noon']
groups.dial.forEach(k=>pages[k]=pages.builder)
Object.keys(styles).forEach(n=>pages[n]=pages.builder)
