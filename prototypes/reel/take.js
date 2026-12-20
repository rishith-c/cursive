// A seekable 13 second study. Timings below are in frames at 60 Hz.
// The fitted cubics in docs/reel-analysis.md parameterize time on x.
function ease(t,[x1,y1,x2,y2]){
  if(t<=0||t>=1)return t<=0?0:1;
  const cubic=(s,a,b)=>s*(3*(1-s)*(1-s)*a+3*s*(1-s)*b+s*s);
  let lo=0,hi=1;
  for(let i=0;i<15;i++){
    const m=(lo+hi)/2;
    if(cubic(m,x1,x2)<t)lo=m;else hi=m;
  }
  return cubic((lo+hi)/2,y1,y2);
}

function playTake(run,time){
  const ask=$('#ask'),live=$('#live'),title=$('h1');
  ask.hidden=live.hidden=false;
  ask.inert=live.inert=true;
  fitMetrics();fitWord();
  orb??=createOrb();
  const dot=$('#stop'),bounds=dot.getBoundingClientRect();
  const base=$('main').getBoundingClientRect();
  const x0=bounds.x-base.x+bounds.width/2,y0=bounds.y-base.y+bounds.height/2;
  const r0=bounds.width/2;
  const c=$('#air').getContext('2d');
  const controls=$('#choices');
  const buttons=Array.from(controls.children);
  const slots=buttons.map(b=>[b.offsetLeft,b.offsetWidth]);
  const pill=document.createElement('div');
  pill.style.cssText='position:absolute;background:#211f22;height:44px;border-radius:24px;top:0';
  controls.prepend(pill);
  for(const b of buttons)b.style.cssText='position:relative;background:transparent';
  const letters=(el)=>{
    const glyphs=[];
    for(const node of [...el.childNodes]){
      if(node.nodeType===1){glyphs.push(node);continue}
      for(const ch of node.textContent){
        const glyph=document.createElement('span');
        glyph.style.display='inline-block';
        glyph.textContent=ch;
        node.before(glyph);glyphs.push(glyph);
      }
      node.remove();
    }
    return glyphs;
  };
  const word=letters($('#word'));
  const metrics=[$('#miles'),$('#pace')].map(letters);
  const rings=document.createElement('canvas');
  rings.width=1179;rings.height=2556;
  ask.after(rings,live);
  const band=rings.getContext('2d');
  band.scale(3,3);
  const appear=(el,p,dy)=>{
    el.style.opacity=p;
    el.style.transform='translateY('+(1-p)*dy+'px)';
  };
  const ink=(el,p)=>el.style.color='rgb('+[17,12,16].map(n=>n+(255-n)*p).join(',')+')';
  function frame(f){
    const move=(start,length,curve=[.20,.70,.28,1])=>ease((f-start)/length,curve);
    const phase=f/60;
    const opening=470;
    const iris=move(opening+7,25,[.52,.07,.66,.84]);
    ask.hidden=f>=opening+32;
    live.hidden=iris===0;
    rings.hidden=f<=opening||ask.hidden;
    write('time',iris>.5?time:minutes(run.startMinutes));
    if(!ask.hidden){
      // Seed, ink and independent settle (reference 29–68).
      const seed=move(1,11,[.16,.27,.34,.98]);
      const rest=move(12,28,[.16,0,1,.97]);
      const fly=move(90,34,[.52,.12,.58,.79]);
      const settle=move(124,41,[.27,.67,.58,1]);
      const lift=move(142,28,[.12,0,.55,.95]);
      const headline=-40*(1-move(90,52,[.28,.03,.31,1]));
      title.style.transform='translateY('+headline+'px)';
      word.forEach((el,i)=>appear(el,move(2+i,19,[.43,.30,.52,1]),11));
      c.setTransform(3,0,0,3,0,0);
      c.clearRect(0,0,393,852);
      c.globalAlpha=move(105,55,[.28,.03,.31,1]);
      air(c,phase,move(142,16));
      c.globalAlpha=1;
      const x=x0-52*(1-seed)+15*(1-rest)+(196.5-x0)*fly;
      const y=y0+headline-15*(1-seed)+(260-y0)*fly-42*lift;
      const r=r0*seed+fly*(155-r0)-30*settle;
      if(r>0)orb(c,x,y,r,3,f>=133,phase*.52);
      const stop=move(123,22,[.25,0,.67,1]);
      dot.style.opacity=stop;
      if(stop)orb(dot.getContext('2d'),50,50,50,3,false,phase*.52);

      // Choice capsule stretches before the midpoint (308–354).
      const enter=move(138,33,[.52,.17,.46,.94]);
      appear(controls,enter,34);
      appear($('#context'),move(155,32),20);
      appear($('#find'),move(163,32),17);
      $('#find').style.translate='-50% 0';
      const travel=move(235,46,[.66,0,.44,.93])-move(323,46,[.66,0,.44,.93]);
      const stretch=17*Math.sin(Math.PI*travel);
      const [left,width]=slots[0],[next,w]=slots[1];
      pill.style.left=left+(next-left)*travel-stretch/2+'px';
      pill.style.width=width+(w-width)*travel+stretch+'px';
      const tint=move(254,6)-move(342,6);
      ink(buttons[0],1-tint);ink(buttons[1],tint);
      $('#word').style.display=travel>.5?'none':'';
      if(!$('#rideWord')){
        const ride=document.createElement('span');
        ride.id='rideWord';ride.textContent='Ride';ride.style.fontSize='144px';
        title.prepend(ride);
      }
      $('#rideWord').style.display=travel>.5?'':'none';
      const fold=travel>.5?1-travel:travel;
      title.style.transform+=' perspective(550px) rotateX('+(travel>.5?-1:1)*fold*175+'deg)';
      title.style.filter='blur('+fold*6+'px)';
    }

    // Four staggered bands with a paper core (546–578). No screen dissolve.
    if(!rings.hidden){
      band.clearRect(0,0,393,852);
      for(const [j,color] of ['#06281a','#0b6b45','#3fae6a','#cfebd3'].entries()){
        const p=move(opening+2.5*j,28,[.56,.15,.84,.71]);
        if(!p)continue;
        const radius=123+660*p;
        const shade=band.createRadialGradient(196.5,218,radius-16,196.5,218,radius);
        shade.addColorStop(0,color);shade.addColorStop(1,color+'00');
        band.fillStyle=shade;band.fillRect(0,0,393,852);
      }
    }
    if(!live.hidden){
      live.style.background='#f7f3f4';
      live.style.maskImage=iris===1?'none':'radial-gradient(circle at 196.5px 218px, black '+(iris*700)+'px, transparent '+(iris*700+15)+'px)';
      drawHills((f-opening)*.015);
      metrics.forEach((glyphs,column)=>glyphs.forEach((glyph,i)=>{
        const p=move(opening+13+column*6+i*3,27);
        glyph.style.transformOrigin='50% 85%';
        glyph.style.transform='perspective(250px) translateY('+(1-p)*40+'px) rotateX('+(p-1)*88+'deg)';
        glyph.style.filter='blur('+(1-p)*5+'px)';
        glyph.style.opacity=p;
      }));
      for(const [j,el] of document.querySelectorAll('#top dt,#details>div,#turn,#pause').entries()){
        appear(el,move(opening+24+3*j,30),22);
      }
    }
  }
  window.seekTake=frame;
  frame(0);
  if(new URLSearchParams(location.search).has('manual'))return;
  const start=performance.now();
  function tick(now){
    const f=Math.max(0,(now-start)*.06);
    frame(f);
    if(f<779)animation=requestAnimationFrame(tick);
    else live.inert=false;
  }
  animation=requestAnimationFrame(tick);
}
