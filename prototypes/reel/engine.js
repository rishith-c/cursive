// Every mode is an ES module at ../modes/<id>/mode.js. See run for a sample.
// All coordinates are logical points. Every draw call is scoped and clipped.
export const ids=['run','night','race','wander','swim','hike','ride','snow','paddle','surf','trail','climb'];
const W=393,H=852;
export const circle=(c,x,y,r,color)=>{
  c.fillStyle=color;c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.fill();
};
export function label(c,str,x,y,size,color,align='left',max=353,italic=false){
  c.save();
  const set=()=>{c.font=italic?'italic 400 '+size+'px "STIX Two Text"':'500 '+size+'px Geist';c.letterSpacing=(size>30?-.044:-.018)*size+'px'};
  set();
  const width=c.measureText(str).width;
  if(width>max){size*=max/width;set()}
  c.fillStyle=color;c.textAlign=align;c.fillText(str,x,y);c.restore();
}
export function strands(c,{color,line,count=82,width=.72}){
  c.save();
  c.strokeStyle=color;c.lineWidth=width;
  for(let i=0;i<count;i++){
    const u=i/(count-1);c.beginPath();
    for(let x=-2;x<=396;x+=2)c.lineTo(x,line(x,u));
    c.globalAlpha=.055+.31*Math.pow(Math.cos(u*4.9),6);c.stroke();
  }
  c.restore();
}
export function material(c,mode,x,y,r,t){
  c.save();c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.clip();
  mode.orb(c,{x,y,r,t,palette:mode.palette});
  c.restore();
}
function paint(c,mode,screen,t,paused){
  const {palette:p,heroes,facts}=mode;
  c.save();c.fillStyle=p.paper;c.fillRect(0,0,W,H);
  const draw=(fn,y,h)=>{
    c.save();c.translate(0,y);c.beginPath();c.rect(0,0,W,h);c.clip();
    fn(c,{w:W,h,t,palette:p,paused});c.restore();
  };
  if(typeof mode[screen]==='function')draw(mode[screen],0,H);
  else if(screen==='ask'){
    draw(mode.landscape,70,300);
    material(c,mode,196.5,218,125,t);
    const word=mode.ask.word;
    label(c,word,178,510,170,p.ink,'center',292);
    c.font='500 170px Geist';c.letterSpacing='-7.48px';
    material(c,mode,195+Math.min(292,c.measureText(word).width)/2,497,13,t);
    label(c,'‹     '+mode.name+'     ›',196,583,21,p.ink,'center');
    mode.ask.facts.forEach(([v,l],i)=>{
      label(c,v,72+124*i,677,33,p.ink,'center',107);
      label(c,l,72+124*i,703,15,p.muted,'center',110);
    });
    label(c,'Start  →',196,784,26,p.ink,'center');
  }else{
    label(c,mode.title,20,79,19,p.ink,'left',200);
    label(c,paused?'Paused':mode.status,373,79,16,p.muted,'right',143);
    heroes.forEach(([v,l],i)=>{
      label(c,v,20+196*i,176,81,p.ink,'left',155);
      label(c,l,22+196*i,210,16,p.muted,'left',157);
    });
    draw(mode.landscape,232,300);
    const cols=facts.length>4?3:2;
    facts.forEach(([v,l],i)=>{
      const x=21+(i%cols)*376/cols,y=593+Math.floor(i/cols)*91;
      label(c,v,x,y,40,p.ink,'left',342/cols);
      label(c,l,x,y+26,16,p.muted,'left',342/cols);
    });
    label(c,mode.cue,21,771,29,p.ink,'left',260);
    label(c,mode.detail,21,798,17,p.muted,'left',258);
  }
  if(mode.immersive&&screen==='live'&&!mode.details){c.restore();return}
  if(screen==='live'){
    circle(c,338,774,35,p.control||p.ink);c.fillStyle=p.symbol||p.paper;
    if(paused)c.fill(new Path2D('M331 762L350 774L331 786Z'));
    else{c.fillRect(329,763,6,22);c.fillRect(341,763,6,22)}
  }
  c.fillStyle=p.ink;c.beginPath();c.roundRect(130,838,133,5,3);c.fill();
  c.restore();
}
export async function boot(){
  const canvas=document.querySelector('canvas'),c=canvas.getContext('2d');
  const turn=document.querySelector('#turn'),go=document.querySelector('#go'),pause=document.querySelector('#pause');
  const reduce=matchMedia('(prefers-reduced-motion: reduce)');
  c.scale(3,3);
  const load=async id=>{
    if(!ids.includes(id))throw Error('Unknown mode '+id);
    const {default:mode}=await import('../modes/'+id+'/mode.js');
    if(mode.id!==id)throw Error('Wrong mode id');
    return mode;
  };
  let mode=await load(new URLSearchParams(location.search).get('mode')||'run');
  await Promise.all([document.fonts.load('500 80px Geist'),document.fonts.load('italic 400 80px "STIX Two Text"')]);
  let paused=false,t=0,last=0,view,transfer,drag,busy=false;
  function draw(){
    pause.hidden=view!=='live'||(mode.immersive&&!mode.details);
    if(transfer&&view==='ask'){
      const p=Math.min(1,(performance.now()-transfer.start)/650);
      const u=p*p*(3-2*p);
      paint(c,transfer.old,view,t,paused);
      c.save();
      c.beginPath();c.arc(196.5,218,u*675,0,Math.PI*2);c.clip();
      paint(c,mode,view,t,paused);c.restore();
      // Retain both materials at the boundary while the incoming pigment
      // moves across the orb on a soft, undulating edge.
      const b=transfer.brush;
      b.clearRect(0,0,250,250);
      material(b,transfer.old,125,125,125,t);
      b.globalCompositeOperation='destination-in';
      for(let y=0;y<250;y+=2){
        const x=350*u-50+Math.sin(y*.047+u*5)*22;
        const g=b.createLinearGradient(x-23,0,x+23,0);
        g.addColorStop(0,'transparent');g.addColorStop(1,'black');
        b.fillStyle=g;b.fillRect(0,y,250,2);
      }
      b.globalCompositeOperation='source-over';
      c.drawImage(b.canvas,71.5,93,250,250);
      if(p===1)transfer=null;
    }else paint(c,mode,view,t,paused);
    if(drag&&view==='ask'){
      c.save();c.translate(196.5,218);c.rotate(drag.dx/92);material(c,mode,0,0,125,t);c.restore();
    }
    canvas.ariaLabel=[mode.name,view,...(view==='live'?[...mode.heroes,...mode.facts,mode.cue]:mode.ask.facts),mode.immersive?'Demo, tap for controls':''].join(' · ');
  }
  function show(){
    transfer=null;paused=false;pause.ariaLabel='Pause';
    view=location.hash==='#ask'?'ask':'live';
    pause.hidden=view!=='live';turn.hidden=go.hidden=!pause.hidden;
    draw();
  }
  window.onhashchange=show;
  canvas.onclick=()=>{
    if(view!=='live'||!mode.onTap)return;
    mode.onTap();draw();
  };
  canvas.onkeydown=e=>{if(e.key==='Enter'||e.key===' ')canvas.click()};
  canvas.tabIndex=mode.onTap?0:-1;
  go.onclick=()=>location.hash='live';
  pause.onclick=()=>{paused=!paused;pause.ariaLabel=paused?'Resume':'Pause';draw()};
  async function advance(direction){
    if(busy||transfer)return;
    busy=true;
    for(let j=1;j<ids.length;j++){
      const id=ids[(ids.indexOf(mode.id)+j*direction+ids.length)%ids.length];
      const old=mode;
      try{mode=await load(id)}catch(e){if(e instanceof TypeError)continue;busy=false;throw e}
      if(!reduce.matches){
        const layer=document.createElement('canvas');layer.width=layer.height=500;
        const brush=layer.getContext('2d');brush.scale(2,2);
        transfer={old,start:performance.now(),brush};
      }
      history.replaceState(null,'','?mode='+id+'#ask');draw();break;
    }
    busy=false;
  }
  turn.onpointerdown=e=>{turn.setPointerCapture(e.pointerId);drag={start:e.clientX,dx:0}};
  turn.onpointermove=e=>{if(drag){drag.dx=e.clientX-drag.start;draw()}};
  turn.onpointercancel=()=>{drag=null;draw()};
  turn.onpointerup=()=>{const dx=drag?.dx||0;drag=null;advance(dx>20?-1:1)};
  turn.onclick=e=>{if(!e.detail)advance(1)};
  turn.onkeydown=e=>{if(['ArrowRight','ArrowLeft'].includes(e.key))advance(e.key==='ArrowRight'?1:-1)};
  function tick(now){
    if(!paused&&!reduce.matches){t+=Math.min(.08,(now-last)/1000);draw()}
    last=now;requestAnimationFrame(tick);
  }
  show();requestAnimationFrame(tick);
}
