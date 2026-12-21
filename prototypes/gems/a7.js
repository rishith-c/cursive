const sets={path:['discover','results','place','sky','ticket','invite']}
const edges={discover:96,results:224,place:380,sky:380,ticket:180,invite:240}
const gestures={}
const views={}
const navBar=selected=>'<nav>'+['Discover','Plans','You'].map((s,i)=>btn(['discover','plans','passport'][i],s,'tab').replace('type="button"',s===selected?'aria-current="page"':'type="button"')).join('')+'</nav>'
const picks=(labels,action,index=0)=>'<div class="choices">'+labels.map((s,i)=>btn(action,s,'chip').replace('type="button"','aria-pressed="'+(i===index)+'"')).join('')+'</div>'
const toggleLine=(label,on=false)=>'<label class="switch">'+label+'<input type="checkbox" role="switch" switch '+(on?'checked':'')+'></label>'
const portraits=(ids=[0,1,5])=>'<div class="stack">'+ids.map(face).join('')+'</div>'
const tile=(to,pic,title,sub,cls='')=>btn(to,photo(pic)+'<span><b>'+title+'</b><small>'+sub+'</small></span>','tile '+cls)
const entry=(to,title,sub,pic='')=>btn(to,(pic?photo(pic):'')+'<span><b>'+title+'</b><small>'+sub+'</small></span>','entry')
const action=(to,title)=>'<footer>'+btn(to,title,'filled')+'</footer>'
function view(id,pic,end,prev,title,sub,content,foot='',corner=''){
 edges[id]=end
 views[id]=()=>heroPhoto(pic,title,sub)+(prev?back(prev):'')+corner+'<section>'+content()+'</section>'+foot
}
function mountA7(p,id){
 if(p.querySelector('.reelSheet'))return mountReel(p,id)
 if(id==='discover'){
   prepareFix(p,'A')
   p.classList.remove('frost','tall')
   el(p,'.glass').remove()
   el(p,'nav').outerHTML=navBar('Discover')
 }
 p.classList.add('a7')
 p.dataset.skin='Navy'
 p.querySelectorAll('.destination,.tile,.flight,.captioned').forEach(card=>{
   card.insertAdjacentHTML('beforeend','<div class="diffuse" aria-hidden="true"><i></i><i></i><i></i></div>')
 })
 p.querySelectorAll('.land canvas').forEach(c=>drawTerrain(c))
 if(gestures[id])gestures[id](p)
 installGlass(p,edges[id])
}
function startA7(){
 Object.assign(screens,views)
 if(params.get("set")==="daylight")return daylight.review()
 if(!board)return show(location.hash.slice(1))
 if(['reel','qr'].includes(params.get('set')))return reviewSheets(params.get('set'))
 if(params.get('set')==='buttons'){
   main.className='buttons'
   for(const [i,label] of ['Now','Black and white','Sky gradient','Sky accents'].entries()){
     const column=document.createElement('figure')
     column.className='option-'+i
     const caption=document.createElement('figcaption')
     caption.textContent=i+'\u2002'+label
     column.append(caption)
     for(const id of ['place','sky']){
       mount(id,null)
       const phone=main.lastElementChild
       column.append(phone)
       if(i>=2&&id==='sky'){
         // The comparison uses the same 5–11 am scrub range as the path.
         const band=el(phone,'.skyband')
         const grade=()=>{
           const t=Number(band.getAttribute('aria-valuenow'))
           const mix=Math.max(0,Math.min(100,(t-446)*100/140))
           phone.style.setProperty('--daylight',mix+'%')
           phone.style.setProperty('--dawn',Math.max(0,(446-t)*100/146)+'%')
         }
         new MutationObserver(grade).observe(band,{attributeFilter:['aria-valuenow']})
         grade()
       }
     }
     main.append(column)
   }
   return
 }
 const ids=sets[params.get('set')||'path']
 ids.forEach(id=>mount(id,null))
}
const events={}
function handleA7(p,b,a){
 if(events[a]){events[a](p,b);return true}
 return false
}
