const $=s=>document.querySelector(s);
const stage=$('#stage'),content=$('#content'),ball=$('#orb'),wave=$('#waves');
const quiet=matchMedia('(prefers-reduced-motion: reduce)');
const cloud=createOrb(),ctx=wave.getContext('2d'),texture=$('#orb canvas').getContext('2d');
const px=v=>v+'px',box=(el,[left,top,width,height])=>Object.assign(el.style,{left:px(left),top:px(top),width:px(width),height:px(height)});
let answer="Flat",spoken="A three-mile run",auto;
let config,W,H,layout,type,style,art,index=0,mode=0,km=false,distance,goal=0,origin,step,theme,start,from,pose;
const selected=new Set(['Run']),decisions={};
const duration=name=>quiet.matches?0:config.motion[name].frames*1000/config.motion.fps;
function ease(key,time){
  if(quiet.matches)return 1;
  const [a,b,c,d]=config.motion[key].curve;
  const curve=(t,x,y)=>3*t*(1-t)*((1-t)*x+t*y)+t**3;
  let l=0,r=1;
  for(let i=0;i<14;i++){const m=(l+r)/2;if(curve(m,a,c)<time)l=m;else r=m}
  return time>=1?1:curve(r,b,d);
}
function item(tag,text,rect,size,action,aria){
  const el=document.createElement(tag);el.textContent=text;
  if(aria)el.setAttribute('aria-label',aria);
  if(action)el.onclick=action;
  box(el,rect);el.style.fontSize=px(size);content.append(el);return el;
}
function pill(text,rect,action,active=false,aria){
  const b=item('button',text,rect,type.secondary,action,aria);
  b.style.borderRadius=px(layout.radius);b.ariaPressed=String(active);
  if(active){b.style.background='var(--ink)';b.style.color='var(--paper)'}
  return b;
}
function format(){return Number((distance*(km?config.distance.kilometersPerMile:1)).toFixed(1))+(km?' km':distance===1?' mile':' miles')}
function end(){
  const target=new URL('../reel/flow.html#ask',location.href);
  const done=()=>{
    const detail={modes:[...selected],miles:distance,goal:config.goals[goal],decisions};
    window.dispatchEvent(new CustomEvent('cursive:finish',{detail}));
    localStorage.setItem('cursive.onboarding',JSON.stringify(detail));
    location.href=target.href;
  };
  if(quiet.matches)return done();
  ball.style.zIndex=3;
  const {radius}=config.motion.sweep;
  const scale=radius/pose[2];
  ball.animate([{transform:'scale(1)'},{transform:'scale('+scale+')'}],{
    duration:duration('rings'),easing:'cubic-bezier('+config.motion.rings.curve+')',fill:'forwards'
  }).onfinish=done;
}
async function next(allow=false){
  if(step.id==='suggestion'&&new URLSearchParams(location.search).has('ask')){
    location.href='../reel/flow.html#route';return;
  }
  if(step.permission){
    // An iOS host owns the system sheet. Never infer access from a tap.
    const id=step.permission;
    decisions[id]=allow?(await window.cursivePermission?.(id)??'unavailable'):'skipped';
    if(step.permission!==id)return;
  }
  if(index===config.steps.length-1)return end();
  show(index+1);
}
function turn(direction){
  if(step.id!=='mode')return;
  mode=(mode+direction+config.modes.length)%config.modes.length;
  show(index,true);
}
function show(i,rotate=false){
  clearTimeout(auto);
  index=i;step={...config.steps[i]};
  const extra=layout.extra;
  const voice=['speak','listen','think','question','answer','suggestion'].includes(step.id);
  if(step.id==='listen'&&spoken!=='A three-mile run')step.headline=spoken;
  if(step.id==='answer')step.headline=answer;
  if(step.id==='suggestion'){
    const miles=Number(spoken.match(/\d+(?:\.\d+)?/)?.[0]||3);
    distance=Math.max(config.distance.min,Math.min(config.distance.max,miles));
    step.headline=answer==='Flat'?'Laurel Loop':'Ridge Trail';
    step.body=format()+' · '+Math.round(distance*10)+' min · '+answer;
  }
  const prev=theme;
  theme=config.modes[step.id==='mode'?mode:0];
  if(rotate&&!quiet.matches){
    const old=content.cloneNode(true);old.removeAttribute('id');old.inert=true;old.ariaHidden='true';
    old.style.cssText='position:absolute;inset:0;pointer-events:none';
    for(const el of old.children)el.style.position='absolute';
    const reveal=document.createElement('div');
    reveal.style.cssText='position:absolute;inset:0;background:'+theme.paper;
    for(const key of ['ink','paper','muted'])old.style.setProperty('--'+key,prev[key]);
    stage.insertBefore(old,wave);
    stage.insertBefore(reveal,wave);
    stage.style.background=prev.paper;
    const center=' at '+step.orb[0]+'px '+step.orb[1]+'px)';
    const opts={duration:duration('sweep'),easing:'cubic-bezier('+config.motion.sweep.curve+')'};
    const clips=[{clipPath:'circle(0px'+center},{clipPath:'circle('+config.motion.sweep.radius+'px'+center}];
    content.animate(clips,opts);
    reveal.animate(clips,opts).onfinish=()=>{old.remove();reveal.remove();stage.style.background='var(--paper)'};
    ball.animate([{transform:'rotate(-65deg) scale(.93)'},{transform:'rotate(0) scale(1)'}],opts);
  }
  for(const key of ['ink','paper','accent','muted'])stage.style.setProperty('--'+key,theme[key]);
  content.replaceChildren();
  const [x,y,size,center]=step.title;
  const stop=['wait','hello','run'].includes(step.id);
  const title=item('h1',step.headline,[x,y,W-2*x,size*style.headingLine],size);
  title.style.cssText+=';line-height:'+style.headingLine+';font-weight:'+style.weight+';letter-spacing:'+style.displayTracking+'em;text-align:'+(center?'center':'left');
  title.tabIndex=-1;
  const measure=document.createElement('span');
  measure.style.cssText='display:inline-block;width:0;height:0;vertical-align:baseline';
  title.append(measure);
  const scale=stage.getBoundingClientRect().width/W;
  const bounds=()=>measure.getBoundingClientRect().left-stage.getBoundingClientRect().left;
  const max=W-2*x-(stop?size*.222:0);
  const natural=Math.max(bounds()/scale-x,center?0:title.scrollWidth>title.clientWidth?title.scrollWidth:0);
  if(!center&&natural>max)title.style.fontSize=px(size*(max-1)/natural);
  const target=step.orb.slice();
  if(stop){
    target[0]=bounds()/scale+target[2]+size*.065;
    target[1]=(measure.getBoundingClientRect().top-stage.getBoundingClientRect().top)/scale-target[2];
    title.ariaLabel=step.headline+'.';
  }
  if(i)item('button','←',layout.back,layout.extra.backFont,()=>{
    const dest={question:'speak',answer:'question',suggestion:'question',think:'speak'};
    show(dest[step.id]?config.steps.findIndex(s=>s.id===dest[step.id]):index-1);
  },'Back');
  const middle=(tag,text,rect,font,fn,aria)=>{
    const el=item(tag,text,rect,font,fn,aria);el.style.textAlign='center';return el;
  };
  if(step.body){
    const body=item('p',step.body.replace('{distance}',format()),[layout.margin,step.bodyY,layout.bodyWidth,130],type.body);
    body.style.fontWeight=style.bodyWeight;body.style.lineHeight=type.bodyLine;
  }
  if(step.id==='mode'){
    const b=middle('button',theme.name,layout.modeName,Math.min(layout.modeFont,extra.heroSizeFactor/theme.name.length),()=>turn(1),'Next mode');
    b.style.letterSpacing=style.displayTracking+'em';
    middle('p',theme.available?'Ready now':'Coming soon',layout.modeState,type.secondary);
    middle('p','Turn to explore · Tap the orb to keep',layout.keep,type.small);
    ball.tabIndex=0;ball.role='button';ball.ariaLabel='Keep '+theme.name;
    ball.ariaPressed=String(selected.has(theme.name));
    const beads=item('div','',layout.modeCounter,type.small);
    beads.style.cssText+=';display:flex;justify-content:center;align-items:center;gap:'+px(extra.beadGap);
    for(const name of selected){
      const bead=document.createElement('span'),m=config.modes.find(v=>v.name===name);
      bead.style.cssText='height:'+px(extra.beadSize)+';width:'+px(extra.beadSize)+';border-radius:50%;background:radial-gradient(at 32% 27%,'+m.light+','+m.accent+' 39%,'+m.shadow+')';
      bead.ariaLabel=name;beads.append(bead);
    }
  }else{
    ball.removeAttribute('tabindex');ball.removeAttribute('role');ball.removeAttribute('aria-label');ball.removeAttribute('aria-pressed');
  }
  if(step.id==='distance'){
    const out=middle('output',format(),layout.distance,extra.distanceFont);
    out.style.letterSpacing=style.displayTracking+'em';
    const slider=item('input','',layout.slider,16,null,'Easy distance');
    const {min,max,step:increment,midpoint}=config.distance;
    const position=d=>d<=midpoint?(d-min)/(midpoint-min)/2:.5+.5*(d-midpoint)/(max-midpoint);
    Object.assign(slider,{type:'range',min:0,max:1000,step:1,value:position(distance)*1000});
    const update=()=>{
      const p=slider.value/1000;
      distance=increment*Math.round((p<.5?min+(midpoint-min)*p*2:midpoint+(max-midpoint)*(2*p-1))/increment);
      out.textContent=slider.ariaValueText=format();
      target[0]=layout.slider[0]+layout.slider[2]*position(distance);
      if(origin===target){pose=target;draw(performance.now())}
    };
    slider.oninput=update;slider.onkeydown=e=>{
      if(e.key==='ArrowRight'||e.key==='ArrowLeft'){
        e.preventDefault();slider.value=position(distance+(e.key==='ArrowRight'?increment:-increment))*1000;update();
      }
    };update();
    const [ux,uy,uw,uh]=layout.units;
    ['Miles','Kilometres'].forEach((s,k)=>pill(s,[ux+k*uw/2,uy,uw/2,uh],()=>{km=!!k;show(i)},km===!!k));
  }
  if(step.id==='goal'){
    config.goals.forEach((text,k)=>{
      const active=goal===k;
      const b=item('button',text,[layout.margin,layout.goalY+k*layout.choiceStep,layout.bodyWidth,layout.choiceHeight],active?extra.goalItalicSize:extra.goalSize,()=>{goal=k;show(i)});
      b.style.textAlign='left';b.style.letterSpacing=style.displayTracking+'em';b.ariaPressed=String(active);
      if(active){b.style.fontFamily=style.italic;b.style.fontStyle='italic';b.style.fontWeight=style.italicWeight;b.style.color=theme.accent}
    });
  }
  if(voice){
    const hint=middle('p','Voice demo · No microphone used',extra.voiceHint,type.small);
    if(step.id==='speak'){
      const input=item('input','',extra.textInput,type.body);
      input.placeholder='Or type your request';input.ariaLabel='Type your request';
      input.style.cssText+=';background:none;border:0;border-bottom:1px solid var(--muted);color:inherit;font-family:inherit;padding:0';
      input.oninput=()=>{
        spoken=input.value.trim()||'A three-mile run';
        action.ariaLabel=action.textContent=input.value?'Use these words':'Try an example';
      };
      input.onkeydown=e=>{if(e.key==='Enter')next()};
      const hold=item('button','',[step.orb[0]-step.orb[2],step.orb[1]-step.orb[2],step.orb[2]*2,step.orb[2]*2],type.body,()=>next(),'Hold to try voice');
      hold.onpointerdown=e=>{e.preventDefault();show(index+1)};
    }
    if(step.id==='question'){
      for(const [k,name] of ['Hills','Flat'].entries())pill(name,extra['answer'+(k+1)],()=>{answer=name;next()},name===answer);
    }
    if(step.id==='listen'||step.id==='think'){
      hint.textContent=step.id==='listen'?'Listening · Demo':'Thinking · Demo';
      if(!quiet.matches){
        if(step.id==='listen'){
          title.animate([{clipPath:'inset(0 100% 0 0)'},{clipPath:'inset(0)'}],{duration:step.headline.length/extra.lettersPerSecond*1000,easing:'steps('+step.headline.length+')'});
        }
        auto=setTimeout(()=>next(),extra.timing[step.id]);
      }
    }
    if(step.id==='answer'&&!quiet.matches)auto=setTimeout(()=>next(),extra.timing.answer);
    if(step.id==='suggestion')hint.textContent='Example route · Demo';
  }
  if(step.permission)item('button','Skip for now',layout.skip,type.secondary,()=>next(false));
  const action=item('button',i===0?'':step.next,layout.bottom,type.cta,()=>next(true),step.next);
  if(i===0){box(action,[0,0,W,H]);action.style.zIndex=2}
  else{action.style.background='var(--ink)';action.style.color='var(--paper)';action.style.borderRadius=px(layout.radius)}
  if(step.id==="question")action.hidden=true;
  start=performance.now();from=pose??target;origin=target;
  if(!quiet.matches&&!rotate){
    const f=config.motion.fold;
    title.animate([{transform:'perspective('+f.perspective+'px) rotateX('+f.angle+'deg)',opacity:0,filter:'blur('+px(f.blur)+')'},{opacity:1,transform:'none',filter:'blur(0)'}],
      {duration:duration(i?'fold':'wake'),easing:'cubic-bezier('+config.motion[i?'fold':'wake'].curve+')'});
  }
  draw(start);title.focus({preventScroll:true});
}
function draw(now){
  const t=quiet.matches?0:now/1000*art.phasePerSecond;
  const u=ease('travel',(now-start)/duration('travel'));
  pose=origin.map((v,i)=>from[i]+(v-from[i])*u);
  let [x,y,r]=pose;
  const elapsed=quiet.matches?1:Math.max(0,(now-start)/1000);
  const beat=2*Math.PI*elapsed/config.motion.permission.pulseSeconds;
  const bounce=Math.abs(Math.sin(elapsed*Math.PI*config.motion.permission.cadence/60));
  let sx=1,sy=1;
  if(step.id==='motion'){y=273-102*bounce;sy=.73+.43*bounce;sx=1.75-sy*.74}
  if(step.id==='health')r*=1+.17*Math.cos(beat/2)**10;
  if(step.id==='listen'){sx=1.23+.26*Math.sin(t*6);sy=.83+.08*Math.cos(t*6)}
  if(step.id==='think')x+=29*Math.sin(t*3.8);
  if(step.id==='answer')sx=1+.23*Math.cos(t*4);
  if(step.id==='location')y-=87*(1-Math.min(1,elapsed/config.motion.permission.dropSeconds))**2;
  if(step.id!=='mode')ball.style.transform='scale('+sx+','+sy+')';

  box(ball,[x-r,y-r,2*r,2*r]);
  ctx.clearRect(0,0,W,H);
  const stroke=(color,width,fn)=>{
    ctx.beginPath();ctx.strokeStyle=color;ctx.lineWidth=width;fn();ctx.stroke();
  };
  const ring=(cx,cy,radius,color,width)=>stroke(color,width,()=>ctx.arc(cx,cy,radius,0,Math.PI*2));
  if(step.id==='mode'&&theme.name==='Swim'){
    const water=ctx.createLinearGradient(0,0,0,H);
    water.addColorStop(0,'#025a97');water.addColorStop(.19,'#089dc2');
    water.addColorStop(.38,'#035697');water.addColorStop(1,'#03113f');
    ctx.fillStyle=water;ctx.fillRect(0,0,W,H);
    for(let j=0;j<art.mode.rayCount;j++){
      const a=j*21-50+Math.sin(t+j)*18;
      ctx.fillStyle='rgba(188,249,255,.035)';
      ctx.beginPath();ctx.moveTo(a,132);ctx.lineTo(a+19,132);ctx.lineTo(a*2-156,500);ctx.fill();
    }
    for(let j=0;j<48;j++)stroke('rgba(221,255,255,.22)',.7,()=>{
      for(let k=0;k<=W;k+=3)ctx.lineTo(k,140+j*.79+8*Math.sin(k/39+t+j*.078)+5*Math.cos(k/17-t+j*.19));
    });
    for(let j=0;j<35;j++)ring(195+185*Math.sin(j*16),450-((j*59+42*t)%260),1+j%5,'#bbf8ff80',.8);
  }else if(step.id==='location'){
    for(let j=0;j<43;j++)stroke('rgba(8,105,64,.46)',.68,()=>{
      for(let k=0;k<401;k+=2){
        const a=(k-196)/65;
        ctx.lineTo(k,185+3.5*j+36*Math.sin(a+j*.045+t*.2)+13*Math.cos(1.9*a+j*.09));
      }
    });
    stroke(config.colors.red,2.4,()=>{ctx.moveTo(x,y);ctx.lineTo(x,326)});
    ctx.fillStyle=config.colors.red;ctx.beginPath();ctx.arc(x,326,5,0,Math.PI*2);ctx.fill();
  }else if(step.id==='suggestion'){
    const path=new Path2D('M66 211C24 158 92 76 147 133C205 195 256 77 320 141C382 204 327 282 266 245C173 189 198 311 115 290Q83 283 66 211Z');
    ctx.save();ctx.setLineDash([Math.min(980,elapsed*1150),1800]);
    for(let j=0;j<29;j++){
      ctx.strokeStyle='rgba(11,107,69,.26)';ctx.lineWidth=.96;ctx.stroke(path);ctx.translate(.29,-.26);
    }
    ctx.restore();
  }else if(step.ribbon){
    const [cy,a]=step.ribbon;
    const glow=ctx.createRadialGradient(x,y,0,x,y,r*art.orbHaloScale);
    glow.addColorStop(0,theme.accent);glow.addColorStop(1,'transparent');
    ctx.fillStyle=glow;ctx.globalAlpha=art.haloOpacity;ctx.fillRect(0,0,W,H);
    ctx.strokeStyle=theme.accent;ctx.lineWidth=art.stroke;
    if(theme.name==='Night'){
      const shine=ctx.createRadialGradient(x,y,48,x,y,art.mode.moonLightRadius);
      shine.addColorStop(0,'white');shine.addColorStop(.6,'#cfefff');shine.addColorStop(1,'transparent');
      ctx.strokeStyle=shine;
    }
    for(let j=0;j<art.strands;j++){
      const s=j/art.strands;
      ctx.beginPath();ctx.globalAlpha=.048+.2*Math.cos(s*4.7)**6;
      for(let k=0;k<400;k+=3){
        const wave=Math.sin(k/art.waveLength+t+s*3.7)+.46*Math.sin(k/35-t-s*3);
        const offset=step.id==='distance'?1-Math.exp(-(((k-x)/46)**2)):1;
        const z=k-(80+((elapsed*300)%345));
        const pulse=step.id==='health'?75*Math.exp(-((z/18)**2))*Math.sin(z*.23):0;
        ctx.lineTo(k,cy+a*wave*offset+pulse);
      }
      ctx.stroke();
    }
    ctx.globalAlpha=1;
  }
  if(['listen','think','answer','question'].includes(step.id)){
    const {waveform:[x,y,w,h],spacing,stroke,caret}=layout.extra;
    const p=step.id==='think'?.75:.29+.14*Math.sin(t*3);
    ctx.fillStyle=config.colors.red;ctx.fillRect(x+w*p,y,caret,h);
    ctx.fillStyle=theme.ink;
    for(let k=spacing;k<w*(1-p);k+=spacing){
      const amp=h*(.35+.58*Math.sin(k*.22+t*8)**2)*(1-k/(w*(1-p)))**2;
      ctx.fillRect(x+w*p+k,y+(h-amp)/2,stroke,Math.max(1,amp));
    }
  }
  if(step.id==='notifications'){
    const p=Math.min(1,elapsed/config.motion.permission.ringSeconds);
    for(let k=0;k<3;k++)ring(261,165,33+p*(35+18*k),'rgba(11,107,69,'+(.11+.59*(1-p))+')',1.25);
    cloud(ctx,261,165,30,3,false,t);
  }
  if(step.id==='think')for(let j=1;j<=3;j++)ring(x,y,r+12*j+Math.sin(t+j)*6,'#0b6b4555',1.3);
  const half=art.orbPixels/2;
  texture.clearRect(0,0,2*half,2*half);
  if(theme.name==='Night'){
    const gradient=texture.createRadialGradient(half*.74,half*.53,half*.12,half,half,half);
    gradient.addColorStop(0,theme.light);gradient.addColorStop(1,theme.accent);
    texture.fillStyle=gradient;texture.beginPath();texture.arc(half,half,half,0,Math.PI*2);texture.fill();
    texture.save();texture.beginPath();texture.arc(half,half,half,0,Math.PI*2);texture.clip();
    texture.fillStyle=theme.shadow;texture.beginPath();texture.ellipse(0,half,half*.86,half*1.2,0,0,Math.PI*2);texture.fill();
    texture.restore();
  }else if(theme.name==='Run'||theme.name==='Swim'){
    cloud(texture,half,half,half,theme.name==='Run'?3:0,r>art.meshMinimumRadius,t);
  }else{
    texture.save();texture.beginPath();texture.arc(half,half,half,0,Math.PI*2);texture.clip();
    const g=texture.createRadialGradient(half*(1+.55*Math.sin(t)),half*.61,0,half,half,half);
    g.addColorStop(0,theme.light);g.addColorStop(.52,theme.accent);g.addColorStop(1,theme.shadow);
    texture.fillStyle=g;texture.fillRect(0,0,2*half,2*half);texture.restore();
  }
}
window.ready=Promise.all([fetch('layout.json').then(r=>r.json()),document.fonts.load('500 80px Geist'),document.fonts.load('italic 400 45px "STIX Two Text"')]).then(([data])=>{
  config=data;[W,H]=config.points;layout=config.controls;style=config.fonts;type=config.type;art=config.art;distance=config.distance.miles;
  stage.style.fontWeight=style.weight;stage.style.letterSpacing=style.bodyTracking+'em';
  wave.width=W*config.scale;wave.height=H*config.scale;ctx.scale(config.scale,config.scale);
  texture.canvas.width=texture.canvas.height=art.orbPixels;
  box($('#bar'),layout.indicator);
  function resize(){
    const s=Math.min(1,innerWidth/W,innerHeight/H);
    Object.assign($('main').style,{width:px(W*s),height:px(H*s)});
    box(stage,[0,0,W,H]);stage.style.transform='scale('+s+')';
  }
  resize();window.addEventListener('resize',resize);
  km=!['US','GB','LR','MM'].includes(new Intl.Locale(navigator.language).maximize().region);
  let pointer;
  const keep=()=>{
    if(step.id!=='mode')return;
    if(selected.has(theme.name))selected.delete(theme.name);else selected.add(theme.name);
    show(index);
  };
  ball.onkeydown=e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();keep()}};
  ball.onpointerdown=e=>{pointer=e.clientX;ball.setPointerCapture(e.pointerId)};
  ball.onpointermove=e=>{
    if(step.id==='mode'&&ball.hasPointerCapture(e.pointerId))ball.style.transform='rotate('+(e.clientX-pointer)*.66+'deg)';
  };
  ball.onpointerup=e=>{
    ball.style.transform='';
    if(Math.abs(e.clientX-pointer)<18)keep();else turn(e.clientX>pointer?-1:1);
  };
  window.onkeydown=e=>{if(step.id==='mode'&&['ArrowLeft','ArrowRight'].includes(e.key))turn(e.key==='ArrowLeft'?-1:1)};
  const isAsk=new URLSearchParams(location.search).has('ask');
  if(!isAsk&&localStorage.getItem('cursive.onboarding')&&!location.search.includes('replay')){
    location.replace('../reel/flow.html#ask');return;
  }
  show(isAsk?config.steps.findIndex(s=>s.id==='speak'):0);
  window.goToStep=id=>show(config.steps.findIndex(s=>s.id===id));
  if(!quiet.matches){
    window.cursiveHaptic?.('soft');
    setTimeout(()=>{if(!index)next()},config.motion.wake.holdMs);
  }
  function animate(now){if(!quiet.matches)draw(now);requestAnimationFrame(animate)}
  requestAnimationFrame(animate);
});
