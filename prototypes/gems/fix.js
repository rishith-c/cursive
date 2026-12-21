// A5. Render the comparisons from the same live screens as the interactive path.
function comparison(){
 const originals={discover:425,ticket:2061,place:1243}
 for(const [id,variant,label] of [
  ['discover',null,'1   Discover before'],['discover','A','2   Discover A'],['discover','B','3   Discover B'],
  ['ticket',null,'4   Ticket before'],['ticket','A','5   Ticket in navy'],
  ['place',null,'6   Place before'],['place','short','7   Short frost'],['place','tall','8   Tall frost']
 ]){
  const frame=document.createElement('figure')
  const caption=document.createElement('figcaption')
  caption.textContent=label
  frame.append(caption)
  if(variant){
   mount(id,variant)
   frame.append(main.lastElementChild)
  }else{
   frame.innerHTML+='<div class="original"><img alt="A4 '+id+'" style="left:-'+originals[id]+'px" src="../../.concepts/gems/A4-path.png"></div>'
  }
  main.append(frame)
 }
}
function prepareFix(p,variant){
 p.classList.add('frost',variant==='short'?'short':'tall')
 const hero=el(p,'.hero')
 hero.insertAdjacentHTML('beforeend','<div class="glass" aria-hidden="true"><i></i><i></i><i></i><i></i></div>')
 if(p.matches('.ticket'))p.dataset.skin='Navy'
 if(!p.matches('.discover'))return
 const a=variant!=='B'
 p.classList.add(a?'homeA':'homeB')
 const faces='<div class="stack">'+face(0)+face(1)+'</div>'
 const friends=el(p,'.friends'),nav=el(p,'nav')
 el(p,'header').innerHTML='<h2>Today’s gem</h2>'+btn('map','Map','quiet')+btn('filter','Filters','quiet')
 if(a){
   if(params.has('noPlan'))friends.remove()
   else friends.outerHTML='<div class="news">'+faces+'<div>Maya and Eli are going to East&nbsp;Peak on Saturday</div>'+btn('join','Join','quiet')+'</div>'
   nav.innerHTML=['Discover','Plans','You'].map((s,i)=>btn(['discover','ticket','profile'][i],s,'tab')).join('')
   nav.firstElementChild.setAttribute('aria-current','page')
 }else{
   friends.remove()
   nav.remove()
   p.insertAdjacentHTML('beforeend',btn('ticket',icon('calendar'),'symbol plans','Plans')+btn('profile',icon('people'),'symbol you','You'))
   el(p,'.destination span').insertAdjacentHTML('beforeend','<div class="savedBy">'+faces+'Maya and Eli saved this</div>')
 }
}
