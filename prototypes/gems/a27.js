// Local interaction study. The two intermediate frames assume notifications
// are already allowed. No native permission or notification is requested here.
const selected27=weekend[+params.get('place')]||weekend[0]
const steps27=['off','press','confirm','on']
function place27(n,state){
 const d=selected27,pic=d===weekend[0]?['fog','mist','road'][n-1]:d.pic
 const title='<h1>'+d.name+'</h1>'
 const header='<header>'+backWeekend+(n===2?title:'')+'<button class="round save" aria-label="Save" aria-pressed="true">'+icon('save')+'</button></header>'
 const when='<b>'+d.day+' '+d.time+'</b>'
 const line='<p>'+d.sky+'</p>'
 const info=when+line
 const toggle='<button class="watch" role="switch" aria-checked="'+(state!=='off')+'" aria-label="Tell me when the sky is good"><span>Tell me when the sky is good</span><i aria-hidden="true"></i></button>'
 const before=['Get a message the evening before with the best time to leave.','The evening before, we’ll send the best hour and when to leave.','The night before, get a message with the best hour and when to leave.'][n-1]
 const after=['We’ll check '+d.name+' and let you know at 7 PM the evening before.','At 7 PM the night before, we’ll send the best hour and when to leave.','We’ll watch the forecast here. If it looks good, we’ll tell you at 7 PM the night before.'][n-1]
 const feedback='<div class="feedback" aria-live="polite"><small class="before">'+before+'</small><small class="confirmed">'+icon('check',20)+'Watching '+d.name+'</small><small class="after">'+after+'</small></div>'
 const watch='<section>'+toggle+feedback+'</section>'
 const hero=n===1?'<div class="capture edge" data-frost>'+photo(pic)+'<div class="caption">'+title+info+'</div>'+watch+'</div>':
 n===2?'<div class="wide">'+photo(pic)+'</div><div class="forecast">'+info+'</div>'+watch:
 '<div class="capture" data-frost>'+photo(pic)+'<div class="caption">'+title+'</div></div><div class="forecast">'+info+'</div>'+watch
 const body='<div class="details"><p>'+d.detail+'</p><b>'+d.miles+' mi away · '+d.drive+' min drive</b>'+creditV1(pic)+'</div>'
 const foot='<footer><button class="directions">'+icon('location',18)+'Directions</button><button class="primary">Plan it</button></footer>'
 return frameV1(n,state,header+hero+body+foot,'6:00')
}
function wire27(a,n,state){
 const watch=a.querySelector('.watch'),save=a.querySelector('.save')
 if(!rootV1.hasAttribute('data-big')&&a.clientWidth>=350)fitFirstView(a)
 returnWeekend(a,'a26.html?option='+n)
 save.onclick=()=>save.setAttribute('aria-pressed',String(save.getAttribute('aria-pressed')!=='true'))
 let timers=[]
 function show(step){
   a.dataset.step=step
   watch.setAttribute('aria-checked',String(step!=='off'))
   const showing=step==='on'?2:step==='confirm'?1:0
   a.querySelectorAll('.feedback small').forEach((el,i)=>el.setAttribute('aria-hidden',String(i!==showing)))
 }
 show(state)
 watch.onclick=()=>{
   timers.forEach(clearTimeout)
   if(watch.getAttribute('aria-checked')==='true')return show('off')
   if(matchMedia('(prefers-reduced-motion: reduce)').matches)return show('on')
   show('press')
   timers=[setTimeout(()=>show('confirm'),130),setTimeout(()=>show('on'),1190)]
 }
}
window.ready=renderV1(steps27,place27,wire27)
