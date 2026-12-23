// Columns carry the corresponding A23 place crop into Discover.
// After Skip the example assumes a town was chosen, with no saved feed.
glyphs.profile='M16 7a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM4 21a8 7 0 0 1 16 0Z'
const nav25='<nav>'+['Discover','Plans','You'].map((label,i)=>'<button'+(!i?' aria-current="page"':'')+'>'+icon(['compass','calendar','profile'][i])+label+'</button>').join('')+'</nav>'
const moments25=['handoff','late','complete','skip','found','settled']
const facts25='<div class="caption"><h2>Mount Tam</h2><p>Peak · 14 mi · 2,572 ft high</p><b>Tomorrow at 7:05 AM</b></div>'
const intro25='<header><b>San Francisco</b><h1>What do you want to see?</h1><div class="ask">'+icon('search',20)+'<input aria-label="Ask" placeholder="What do you want to see?"></div><div class="ideas"><button>Above the clouds</button><button>A peak for sunset</button></div></header>'
const detail25='<div class="title"><h1>Today’s gem</h1><div><button>Map</button><button>Filters</button></div></div>'
const later25='<div class="nearby">'+'<div class="thumb">'+photo('bridge')+'</div>'+'<div><b>Golden Gate Bridge</b><small>Viewpoint · 4.2 mi</small><small>Ion (Ivan) Sipilov · Unsplash</small></div></div>'

function discover25(n,state){
 const pic=['road','mist','fog'][n-1]
 const card='<div class="lead capture" data-frost>'+photo(pic)+facts25+'</div>'
 const intro=intro25.replace('What do you want to see?</h1>',['Where should we go?','What do you want to see?','What’s worth waking up for?'][n-1]+'</h1>')
 return frameV1(n,state,intro+detail25+card+creditV1(pic)+later25,'5:20').replace('</article>',nav25+'</article>')
}
function smallCopy(parent,source){
 const tiny=document.createElement('canvas')
 tiny.width=18;tiny.height=18;tiny.className='tiny'
 const w=source.naturalWidth||source.width,h=source.naturalHeight||source.height
 const crop=source.tagName==='IMG'
 tiny.getContext('2d').drawImage(source,0,crop?(h-w)/2:0,w,crop?w:h,0,0,18,18)
 parent.append(tiny)
}
function wire25(a,n,step){
 const lead=a.querySelector('.lead'),full=lead.querySelector('canvas')
 full.classList.add('largePhoto')
 if(n===2){
   smallCopy(lead,full)
   smallCopy(a.querySelector('.thumb'),a.querySelector('.thumb img'))
 }
 const input=a.querySelector('input')
 const apply=state=>{
   a.dataset.step=state
   input.placeholder=rootV1.dataset.big!==undefined?'Ask':state==='skip'?'Ask for a view':'What do you want to see?'
 }
 apply(step)
 a.querySelectorAll('.ideas button').forEach(b=>b.onclick=()=>{input.value=b.innerText;input.focus()})
 if(!sheetMode&&['handoff','skip'].includes(step)){
   const start=moments25.indexOf(step)
   for(const [i,t] of [560,1550].entries())setTimeout(()=>apply(moments25[start+i+1]),t)
 }
}
window.ready=renderV1(moments25,discover25,wire25)
