// Rendered boards show every state. Plain pages and ?option=2 show just the product.
const sheetMode=params.has('sheet')
const rootV1=document.documentElement
if(sheetMode)rootV1.dataset.sheet=''
if(params.has('big'))rootV1.dataset.big=''
for(const dim of ['width','height'])if(+params.get(dim))rootV1.style.setProperty('--'+dim,+params.get(dim)+'px')
const variant=Math.max(1,Math.min(3,Number(params.get('option'))||1))
const creditsV1={fog:'Cedric Letsch',mist:'Karthik Sreenivas',gold:'Taisia Karaseva',road:'Kshitij Lawate',bridge:'Ion (Ivan) Sipilov',hills:'Spencer DeMera',coast:'Nate Johnston',ridge:'Aaron Lee',sun:'Ronan Furuta',rock:'Tyler Prahm',trail:'Kevin Martin Jose',grove:'Karthik Sreenivas'}
const creditV1=pic=>'<small class="credit">'+creditsV1[pic]+' · Unsplash</small>'
const frameV1=(n,step,content,time)=>'<article class="v'+n+'" data-step="'+step+'"><div class="viewport"><div class="page">'+status(time)+content+'</div></div></article>'
// Make the initial scroll boundary fall in a gap between lines. Everything
// remains in the scroll view and all text is exposed when the user scrolls.
function fitFirstView(a){
 const vp=a.querySelector('.viewport')
 if(vp.scrollHeight<=vp.clientHeight+1)return
 const bottom=vp.getBoundingClientRect().bottom
 const walker=document.createTreeWalker(vp,NodeFilter.SHOW_TEXT)
 const lines=[]
 for(let t=walker.nextNode();t;t=walker.nextNode()){
   if(!t.textContent.trim()||!t.parentNode.checkVisibility({visibilityProperty:true,opacityProperty:true}))continue
   const range=document.createRange()
   range.selectNodeContents(t)
   for(const box of range.getClientRects())if(box.bottom>bottom-92&&box.top<bottom)lines.push(box)
 }
 // Keep ready and pending purchase controls aligned at identical text scales.
 let inset=0
 for(const line of lines.sort((a,b)=>b.bottom-a.bottom)){
   if(line.top<bottom-inset&&line.bottom>bottom-inset)inset=Math.ceil(bottom-line.top)
 }
 if(inset&&inset<96)vp.style.height=(vp.clientHeight-inset)+'px'
}
async function renderV1(states,render,wire){
 const options=sheetMode?[1,2,3]:[variant]
 main.innerHTML=(sheetMode?options.map(n=>'<h2>'+n+'</h2>').join(''):'')+
  (sheetMode?states:[states[params.get('state')|0]||states[0]]).map(step=>options.map(n=>render(n,step)).join('')).join('')
 await Promise.all([document.fonts.ready,...Array.from(document.images,img=>img.decode())])
 await Promise.all(Array.from(main.querySelectorAll('article'),async a=>{
   for(const im of a.querySelectorAll('[data-frost]>img')){
     const box=im.parentNode
     const end=box.querySelector('.caption').offsetTop-6
     const run=Math.min(110,end-24)
     await frostCard(im,null,[end-run,run,15])
   }
   await wire(a,Number(a.className.slice(1)),a.dataset.step)
   if(rootV1.hasAttribute('data-big')||a.clientWidth<350)fitFirstView(a)
 }))
}
