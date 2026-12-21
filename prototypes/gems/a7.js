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
 installGlass(p,edges[id],id==='sky'?.39:id==='invite'?.76:.5)

}
function startA7(){
 Object.assign(screens,views)
 if(!board)return show(location.hash.slice(1))
 const ids=sets[params.get('set')||'path']
 ids.forEach(id=>mount(id,null))
}
const events={}
function handleA7(p,b,a){
 if(events[a]){events[a](p,b);return true}
 return false
}
