function weekendView(n,state){
 const full=state==='three'
 const items=weekend.slice(0,full?3:1)
 const head='<header>'+backWeekend+'<h1>This weekend</h1></header>'
 function pick(d,i){
   const first=i===0, cover=first&&n!==3
   const glass=cover?' capture'+(n===1?' edge':''):''
   const pic=photo(d.pic)
   const day=n===3?'':(first?d.day:d.day.slice(0,3))+' '
   const time='<b>'+day+d.time+'</b>'
   const title='<h2>'+d.name+'</h2>'
   const copy='<div class="caption">'+(n===3?time+title:title+time)+'<p>'+d.sky+'</p><small>'+d.drive+' min drive</small></div>'
   if(cover&&n===1)return '<div class="pick pick0'+glass+'" data-frost>'+pic+'<a href="a27.html?option=1" title="'+creditsV1[d.pic]+' · Unsplash">'+copy+'</a></div>'
   return '<a class="pick pick'+i+glass+'" href="a27.html?option='+n+'&place='+i+'"'+(cover?' data-frost':'')+' title="'+creditsV1[d.pic]+' · Unsplash">'+pic+copy+'</a>'
 }
 const [first,...others]=items.map(pick)
 const more=state==='free'?'<section class="more"><h2>Two more this weekend</h2><p>Your first pick is free. See the other two with Cursive Pro.</p><a href="a24.html?option='+n+'">See Pro options '+icon('next',17)+'</a></section>':
  '<section class="more"><h2>Just one this weekend</h2><p>Only East Peak looks good nearby. Check back Thursday for next weekend.</p></section>'
 const list=n===3?'<h3>Saturday</h3>'+first+(full?others[0]+'<h3>Sunday</h3>'+others[1]:''):first+(full?'<section class="rest">'+others.join('')+'</section>':'')
 return frameV1(n,state,head+list+(full?'':creditV1(items[0].pic)+more),'6:00')
}
window.ready=renderV1(['three','free','one'],weekendView,a=>returnWeekend(a,'a25.html'))
