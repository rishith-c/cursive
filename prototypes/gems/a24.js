const plans24=[['Yearly','$29.99','year'],['Monthly','$4.99','month']]
const benefits24=[
 ['Alerts for every place','Free watches one place. Pro watches them all.'],
 ['Weekend picks','Get three ideas every Thursday evening.'],
 ['Unlimited plans','Make more than one plan a week.'],
 ['All land styles','See the terrain in Clay, Snow and more.']
]
const pics24=['fog','mist','road']
const message24='<b>Mount Tam, tomorrow 7:05.</b> Fog below, clear above. Leave 5:50.'
const terms24=i=>'7 days free, then '+plans24[i][1]+' a '+plans24[i][2]+'. Renews automatically. Cancel anytime.'
function pro24(n,state){
 const pic=pics24[n-1],waiting=state==='waiting'
 const close='<button class="round" aria-label="Close">'+icon('x')+'</button>'
 const heading='<header><h1>Cursive Pro</h1>'+close+'</header>'
 const notice=n===1?'<div class="capture edge" data-frost>'+photo(pic)+heading+'<div class="caption"><p>'+message24+'</p></div></div>':
 n===2?'<div class="capture alert">'+photo(pic)+'<div class="notification"><div><b>Cursive</b><span>7:00 PM</span></div><p>'+message24+'</p></div></div>':
 '<div class="letter"><p>'+message24+'</p>'+photo(pic)+'</div>'
 const features='<div class="perks">'+benefits24.map(([title,detail])=>'<div><b>'+title+'</b><small>'+detail+'</small></div>').join('')+'</div>'
 const options='<div class="options">'+plans24.map(([name,price,period],i)=>'<button aria-pressed="'+(!i)+'"'+(waiting?' disabled':'')+'><span>'+name+'</span><b>'+(waiting?'':price+' / '+period)+'</b></button>').join('')+'</div>'
 const legal='<div class="legal"><button>Restore</button><button>Terms</button><button>Privacy</button></div>'
 const payment='<div class="payment">'+options+'<small class="terms" aria-live="polite">'+(waiting?'Subscriptions renew automatically. Cancel anytime.':terms24(0))+'</small></div>'+
 (waiting?'<button class="primary wait" aria-label="Waiting for App Store prices" disabled><i></i></button>':'<button class="primary">Start 7 days free</button>')+legal
 return frameV1(n,state,(n===1?'':heading)+notice+creditV1(pic)+features+payment,'7:00')
}
function wire24(a,n,state){
 const options=Array.from(a.querySelectorAll('.options button'))
 options.forEach((b,i)=>b.onclick=()=>{
   options.forEach((el,j)=>el.setAttribute('aria-pressed',i===j))
   a.querySelector('.terms').textContent=terms24(i)
 })
 if(state==='waiting'&&!sheetMode)setTimeout(()=>{
   const next=document.createElement('div')
   next.innerHTML=pro24(n,'ready')
   for(const sel of ['.payment','.primary'])a.querySelector(sel).replaceWith(next.querySelector(sel))
   wire24(a,n,'ready')
 },2200)
}
window.ready=renderV1(['ready','waiting'],pro24,wire24)
