// Cursive, light review build. See README for data boundaries.
// Inert local fixture, also encoded in demo-invite.svg.
const sampleInviteURI = 'cursive://invite/DEMO7CY92X4M'
const params = new URLSearchParams(location.search)
const board = params.has('sheet')
document.body.className = 'A' + (board ? ' board' : '')
const glyphs = {
 restore:'M4 5v6h6M4 11a8 8 0 1 1 2 7',
 back:'M15 5l-7 7 7 7', next:'M9 5l7 7-7 7', down:'M6 9l6 6 6-6',
 x:'M6 6l12 12M18 6L6 18', check:'M4 12l5 5L20 6',
 peak:'M2 19L10 5l5 8 2-4 5 10H2ZM7 11l3 2 2.5-3',
 sun:'M3 17h18M6 20h12M7 17a5 5 0 0 1 10 0M12 9V3m-3 3 3-3 3 3M3 10l2 2m14 0 2-2',
 wave:'M2 7q2-2 5 0t5 0 5 0 5 0M2 12q2-2 5 0t5 0 5 0 5 0M2 17q2-2 5 0t5 0 5 0 5 0',
 compass:'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM16 8l-2.5 5.5L8 16l2.5-5.5Z',
 save:'M5 5q0-2 2-2h10q2 0 2 2v16l-7-5-7 5Z',
 share:'M12 14V2L8 6m4-4 4 4M7 10H5q-1 0-1 2v8q0 1 2 1h12q2 0 2-1v-8q0-2-1-2h-2',
 location:'M3 11L21 3l-8 18-2-8Z',
 mic:'M9 6a3 3 0 0 1 6 0v6a3 3 0 0 1-6 0ZM5 11a7 7 0 0 0 14 0m-7 7v3m-3 0h6',
 search:'M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0Zm-2 5 6 6',
 send:'M12 20V4l-7 7m7-7 7 7',
 tune:'M3 7h4m5 0h9M3 17h10m5 0h3M12 7a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0Zm6 10a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0Z',
 calendar:'M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2ZM3 10h18M8 3v4m8-4v4M8 14h1m3 0h1m-5 3h1',
 map:'M3 6l6-3 6 3 6-3v15l-6 3-6-3-6 3ZM9 3v15m6 3V6',
 people:'M12 8a4 4 0 1 1-8 0 4 4 0 1 1 8 0ZM1 20c0-8 14-8 14 0M16 4a4 4 0 0 1 0 8m1 3q6 0 6 5',
 car:'M4 10l2-5h12l2 5M4 19v2m16-2v2M4 10h16q2 0 2 3v5H2v-5q0-3 2-3ZM6 14h1m10 0h1',
 cloud:'M6 18a4 4 0 1 1 1-8 6 6 0 0 1 12 1 3.5 3.5 0 0 1-1 7Z',
 bag:'M8 6V5a4 3 0 0 1 8 0v1M9 6h6q5 0 5 6v9H4v-9q0-6 5-6ZM8 20v-6h8v6M10 10h4',
 chat:'M5 18C-3 11 4 3 12 3s11 5 10 10-7 8-13 6l-6 2Z',
 pause:'M8 5v14m8-14v14', flag:'M5 22V4q4-3 8-1t7 0v11q-3 2-7 0t-8 1',
 camera:'M3 7h4l2-3h6l2 3h4v13H3ZM16 13a4 4 0 1 1-8 0 4 4 0 1 1 8 0Z',
 play:'M6 4l14 8-14 8Z', plus:'M12 4v16M4 12h16'
}
const icon = (name,size=22)=>`<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="${glyphs[name]}"/></svg>`
const btn=(action,label,style='',aria='')=>`<button type="button" class="${style}" data-do="${action}" ${aria?'aria-label="'+aria+'"':''}>${label}</button>`
const circle=(action,name,aria)=>btn(action,icon(name),'circle',aria)
const photo=(name,cls='')=>`<img class="${cls}" alt="" src="photos/${name}.jpg">`
const row=(glyph,title,note)=>`<div class="row">${icon(glyph)}<div><b>${title}</b><small>${note}</small></div></div>`
const ask=(text='What view do you want?')=>`<form>${icon('search')}<input aria-label="${text}" placeholder="${text}" autocomplete="off">${btn('mic',icon('mic'),'voice','Dictate')}</form>`
const chips=(labels,action)=>`<div class="chips">${labels.map(([glyph,label])=>btn(action,icon(glyph,17)+label,'chip')).join('')}</div>`
const actionBar=(...actions)=>`<footer>${actions.join('')}</footer>`
const patch='<img class="badge" alt="Mount Tam East Peak patch" src="patch.svg">'
const tabbar=`<nav>${[['discover','compass','Discover'],['map','map','Map'],['plans','calendar','Plans'],['profile','people','You']].map(([a,i,n])=>btn(a,icon(i,23)+n)).join('')}</nav>`
const status=time=>`<aside>${time}<svg width="78" height="14" viewBox="0 0 78 14" fill="currentColor"><path d="M1 12V9h3v3zm5 0V7h3v5zm5 0V4h3v8zm5 0V2h3v10z" stroke="currentColor" stroke-linejoin="round"/><path d="M25 5q8-8 17 0l-2 2q-6.5-6-13 0zm3 3q5.5-5 11 0l-2 2q-3.5-3-7 0zm3 3q2.5-2.5 5 0l-2.5 3Z"/><rect x="49" y="1" width="25" height="12" rx="4" stroke="currentColor" fill="none" opacity=".65"/><rect x="51" y="3" width="21" height="8" rx="2"/><path d="M76 5q4 2 0 4Z"/></svg></aside>`
const heading=(title,sub)=>`<h1>${title}</h1><p>${sub}</p>`
const pages={
 discover:['forest',344,'','',()=>`
   <div class="city">${icon('location',16)}San Francisco</div>
   <div class="query">${ask()}${chips([['peak','Above the clouds'],['sun','A peak for sunset'],['wave','Swimming hole'],['wave','Hidden beach'],['peak','Snowy trail'],['sun','Easy and pretty'],['compass','Somewhere nobody goes']],'example')}</div>
   <div class="feed">${rings()}<header><h2>Today’s gem</h2>${btn('kit',icon('tune',20)+' Filters')}</header>
   ${[['fog','Mount Tamalpais','Peak · 16 mi · Good chance above the clouds','Look out over the bay from East Peak.'],['trail','Marin Headlands','Coast · 9 mi','Stairs lead down to a coastal overlook.'],['grove','Mount Tam woods','Forest · 15 mi','A winding road through the trees.'],['bridge','Golden Gate Bridge','Viewpoint · 6 mi','See the bridge from the Marin hills.'],['hills','Marin hills','Hills · 14 mi','Grassy ridges rise above the forest.'],['coast','Marin coast','Coast · 12 mi','Wooded cliffs beside the ocean.']].map(([p,title,tag,line],i)=>`<article>${btn('detail',photo(p)+'<span><small>'+tag+'</small><strong>'+title+'</strong>'+line+'</span>','place')}${circle('save','save','Save '+title)}</article>`).join('')}${btn('results','Thursday Scout · Three weekend plans','scout')}</div>${tabbar}`],
 detail:['walk',496,'discover','',()=>`
   <div class="title">${heading('Mount Tamalpais','East Peak &nbsp;·&nbsp; Marin County, CA')}</div>
   <section><h2>Above the bay</h2>
   <p>On a clear day you can see all the way to Mount Diablo from the lookout.</p>
   ${row('peak','Plank Walk Trail','0.3 mi up · Moderate · Rocky near the top')}
   ${row('car','16 mi away · Paid parking','East Peak lot · Park opens at 7 AM')}
   ${btn('report', 'Report a problem','link')}${btn('credit','Photo by Kevin Wolf','link')}</section>
   ${actionBar(btn('maps',icon('location',18)+'Directions','secondary'),btn('pay','Plan it','primary'))}`],
 pay:['sun',244,'builder','',()=>`
   <div class="title">${heading('Cursive Pro','Try everything free for 7 days.')}</div>
   <section>
    <div class="benefitObjects">
     <div><div class="pass">${photo('fog')}East Peak<div class="barcode"></div></div>Unlimited<br>plans</div>
     <div><div class="watch">${dial()}</div>Sky Dial<br>alerts</div>
     <div>${patch}Seasonal<br>patches</div>
    </div>
    <div class="trialTimes"><div><b>Today</b>Free access starts</div><div><b>Day 5</b>Trial reminder</div><div><b>Day 7</b>First payment</div></div>
    ${btn('price','<i></i><b>Yearly<small>About $2.50/mo</small></b><b>$29.99/year</b>','price active')}
    ${btn('price','<i></i><b>Monthly</b><b>$4.99/month</b>','price')}
    <p class="terms">Renews automatically at <b>$29.99/year</b> after the trial. Cancel anytime in Settings.</p>
   </section>
   ${actionBar(btn('trial','Start 7 days free','primary'))}<div class="legal">${['Restore purchases','Terms','Privacy'].map(n=>btn('legal',n)).join('')}</div>`],
}
function screen(key){
 const [pic,height,back,caption,content]=pages[key]
 const right=key==='detail'?circle('save','save','Save Mount Tamalpais'):key==='discover'?circle('credit','camera','Photo credits'):''
 return `<div class="phone ${key} ${pic}" style="--height:${height}px;--photo:url(photos/${pic}.jpg)">
 <div class="hero"></div>${status(key==='live'?'7:14':'9:41')}
 <div class="bar">${back?circle(back,key==='pay'||key==='kit'?'x':'back','Back'):''}<b>${caption}</b>${right}</div>
 ${content()}<div class="home"></div></div>`
}
const main=document.querySelector('main')
function renderSpecimen(){
 main.innerHTML=['Bricolage Grotesque + Instrument Sans','DM Sans + Hanken Grotesk','Manrope + Inter'].map((pair,i)=>`<div class="pair p${i}"><header>0${i+1} &nbsp; ${pair}</header>${screen('detail')}</div>`).join('')
}
