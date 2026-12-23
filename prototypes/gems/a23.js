// The SF fixture never requests location or notifications from the browser.
const townStudy=rootV1.hasAttribute('data-town')
const flow23=['promise','town','place']
const promise23='Know which morning the view is worth waking up for.'
const townField23='<form><input aria-label="Town or city" placeholder="'+(rootV1.hasAttribute('data-big')?'Town':'Town or city')+'" autocomplete="address-level2" required><button aria-label="Find a morning" type="submit">'+icon('next')+'</button></form>'
const why23='Cursive uses your starting point to find a view nearby and work out when to leave.'
const ask23='<h1>Where are you?</h1><p>'+why23+'</p>'
const button23=(action,text,cls='primary')=>'<button data-action="'+action+'" class="'+cls+'">'+text+'</button>'
function picture23(pic,copy,style){
 return '<div class="capture '+style+'" '+(copy?'data-frost':'')+'>'+photo(pic)+(copy?'<div class="caption">'+copy+'</div>':'')+'</div>'
}
function first23(n,step){
 const skip=button23('skip','Skip','skip')
 const heading='<h1>'+promise23+'</h1>'
 const front='<header>'+(step==='promise'?'<b>Cursive</b>':button23('back',icon('back'),'round').replace('<button','<button aria-label="Back"'))+skip+'</header>'
 const advance=button23('town','Find a morning')
 const locate=button23('place','Use my location')
 const title='<h1>Mount Tam</h1>',when='<b>Tomorrow at 7:05 AM</b>'
 const next='<p>Fog below the summit, clear sky above. Leave at 5:50 AM.</p>'
 const alert=button23('watch','Tell me the evening before')
 let body=''
 if(step==='promise'){
   if(n===1)body=picture23('fog',heading,'edge')+creditV1('fog')+advance
   if(n===2)body=photo('bridge','wall')+heading+creditV1('bridge')+advance
   if(n===3)body=picture23('road',heading,'poster')+creditV1('road')+advance
 }else if(step==='town'){
   if(n===1)body=(townStudy?picture23('fog',ask23,'edge')+creditV1('fog'):ask23)+locate+'<p class="alternative">Or type a town</p>'+townField23
   if(n===2)body=picture23('bridge','','panorama')+creditV1('bridge')+ask23+locate+button23('type','Type a town','type')
   if(n===3)body=(townStudy?picture23('road','<h1>Where are you?</h1>','poster')+creditV1('road')+'<p>'+why23+'</p>':ask23)+townField23+locate
 }else{
   if(n===1)body=picture23('road',title,'edge')+creditV1('road')+'<div class="hour">'+when+next+'</div>'
   if(n===2)body=photo('mist','wall')+title+'<div class="hour">'+when+next+'</div>'+creditV1('mist')
   if(n===3)body=picture23('fog',title+when,'poster')+creditV1('fog')+next
   body+=alert
 }
 return frameV1(n,step,front+body,'5:20')
}
function wire23(a,n,step){
 if(sheetMode)return
 const finish=()=>location.href='a25.html?option='+n+(step==='place'?'':'&state=3')
 const bind=()=>{a.querySelector('form').onsubmit=e=>{e.preventDefault();if(e.target.querySelector('input').value.trim())go('place')}}
 const go=async to=>{
   if(to==='skip')return finish()
   if(to==='back')to=flow23[flow23.indexOf(step)-1]
   if(to==='type'){
     a.querySelector('.type').outerHTML=townField23
     bind()
     a.querySelector('input').focus()
     return
   }
   if(to==='watch'){
     const b=a.querySelector('.primary')
     b.textContent='View Discover'
     b.dataset.action='skip'
     b.insertAdjacentHTML('beforebegin','<p role="status">Mount Tam is on your watch list.</p>')
     return
   }
   await renderV1([to],first23,wire23)
 }
 if(a.querySelector('form'))bind()
 a.querySelectorAll('[data-action]').forEach(b=>b.onclick=()=>go(b.dataset.action))
}
window.ready=renderV1(townStudy?['town']:flow23,first23,wire23)
