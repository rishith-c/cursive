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
 if(!board&&['path12','path13'].includes(params.get('set'))){
   const changed=['discover','place','ticket'].includes(id)
   main.className=changed?'buttons path12':''
   if(changed){
     const sample=document.createElement('figure')
     applyEdge(sample,p,params.get('set')==='path13'?Number(params.get('look')||3):2)
     main.append(sample)
     sample.append(p)
   }
 }
}
const edgeNames=['White base','Moment','Photo','Photo + moment']
function applyEdge(sample,phone,look){
 sample.className=look?'option-2':'option-0'
 sample.dataset.edge=look
 if(look!==3)return
 const [photo,credit]=phone.matches('.place')?['gold','Taisia Karaseva']:
   phone.matches('.ticket')?['sun','Ronan Furuta']:['fog','Cedric Letsch']
 el(phone,'.hero img').src='photos/'+photo+'.jpg'
 if(phone.matches('.place'))el(phone,'.credits').lastChild.textContent='Photo by '+credit
}
function edgeSheet(set){
 const compare=set==='path13'
 main.className='buttons path12'+(compare?' path13':'')
 for(const [id,title] of [['discover','Discover'],['place','Place'],['ticket','Plan']]){
   for(const look of compare?[1,2,3]:[0,2]){
     const sample=document.createElement('figure'),label=document.createElement('figcaption')
     label.textContent=compare?look+'  '+edgeNames[look]+'  ·  '+title:title+'  ·  '+(look?'Sky gradient':'White base')
     mount(id,null)
     const phone=main.lastElementChild
     applyEdge(sample,phone,look)
     sample.append(label,phone)
     main.append(sample)
   }
 }
}
function startA7(){
 Object.assign(screens,views)
 if(params.get("set")==="daylight")return daylight.review()
 if(!board)return show(location.hash.slice(1))
 if(['path12','path13'].includes(params.get('set')))return edgeSheet(params.get('set'))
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
