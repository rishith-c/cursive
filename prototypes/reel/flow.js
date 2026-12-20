'use strict';
const $=selector=>document.querySelector(selector);
const motion=matchMedia('(prefers-reduced-motion: reduce)');
const minutes=n=>Math.floor(n/60)+':'+String(Math.floor(n%60)).padStart(2,'0');
function write(selector,value){
  const el=$(selector);
  el.textContent=String(value);
  if(el.textContent.includes('.')){
    const dot=document.createElement('span');
    dot.className='period';
    const [a,b]=el.textContent.split('.');
    el.setAttribute('aria-label',el.textContent);
    el.replaceChildren(a,dot,b);
  }
}

function makeHills(rows,at){
  const W=393,c=$('#hills').getContext('2d');
  c.setTransform(3,0,0,3,0,0);
  const stroke=(p,color,width)=>{c.lineWidth=width;c.strokeStyle=color;c.stroke(p)};
  const marker=at/(rows.length-1)*W,ground=486;
  const profile=rows.map(row=>row[0]);
  // Reconstruct the terrain at several spatial scales. All strands pass
  // through the same distance and height at the runner's foot.
  function sample(x,sigma){
    let sum=0,weight=0;
    const center=x/W*(profile.length-1);
    for(let i=Math.max(0,Math.floor(center-4*sigma));i<=Math.min(profile.length-1,center+4*sigma);i++){
      const w=Math.exp(-.5*Math.pow((i-center)/sigma,2));
      sum+=profile[i]*w;weight+=w;
    }
    return sum/weight;
  }
  const layers=[2.3,5.7,10.8].map(sigma=>{
    const anchor=sample(marker,sigma);
    return Array.from({length:W+1},(_,x)=>sample(x,sigma)-anchor);
  });
  const mix=(a,b,t)=>a+(b-a)*t;
  const palette=c.createLinearGradient(0,0,W,0);
  for(const [x,col] of [[0,'#75b98d'],[.19,'#0b6b45'],[.39,'#06281a'],[.49,'#0c582f'],[.67,'#3fae6a'],[.87,'#288050'],[1,'#7ebc93']])palette.addColorStop(x,col);
  // Wind displacement is perpendicular to the course. The red rule never
  // shifts horizontally and the secondary folds collapse at contact.
  const ribbons=Array.from({length:W+1},(_,x)=>{
    const d=x-marker;
    return 1-Math.exp(-Math.pow(d/45,2));
  });
  return function drawHills(phase=0){
    c.clearRect(0,0,W,852);
    for(let i=0;i<=106;i++){
      const u=i/106,p=new Path2D();
      for(let x=0;x<=W;x++){
        const free=ribbons[x];
        const h=u<.5?mix(layers[0][x],layers[1][x],u*2):mix(layers[1][x],layers[2][x],u*2-1);
        const sweep=25*Math.sin(x*.033-u*3.7-phase)+13*Math.sin(x*.057+u*5.2-phase*.65);
        const height=ground-h*(3.0-u*1.76)+free*(u*14+sweep+12*Math.sin(u*4.6-x*.022+phase));
        // Ease the deepest troughs away from the text, preserving the
        // contact point and the first derivative at the join.
        const y=height<=502?height:502+42*Math.tanh((height-502)/42);
        if(x===0)p.moveTo(x,y);else p.lineTo(x,y);
      }
      c.globalAlpha=.049+.24*Math.pow(Math.cos(u*4.7+.2),6);
      stroke(p,palette,.76);
    }
    c.globalAlpha=1;

    c.fillStyle='#f44426';
    c.fillRect(marker-1.4,ground-50,2.8,107);
    const point=new Path2D();point.arc(marker,ground,5.5,0,Math.PI*2);
    c.fill(point);stroke(point,'#f7f3f4',2);
  };
}

let drawHills;
function setLive(run){
  const {samples,liveSample:i,milesPerSample:step,turn}=run;
  const intervals=samples.slice(1,i+1);
  const seconds=Math.round(intervals.reduce((s,a)=>s+a[1]*step,0));
  const gain=intervals.reduce((s,a,k)=>s+Math.max(0,a[0]-samples[k][0]),0);
  const finish=run.startMinutes+Math.round(seconds*(samples.length-1)/i/60);
  write('#route',run.route);
  write('#finish','Finish '+minutes(finish)+' am');
  write('#miles',(step*i).toFixed(2));
  write('#pace',minutes(samples[i][1]));
  write('#elapsed',minutes(seconds));
  write('#remaining',((samples.length-1-i)*step).toFixed(2));
  write('#heart',samples[i][2]);
  write('#climb',Math.round(gain));
  write('#instruction',turn.direction+' in '+turn.feet+' ft');
  write('#street',turn.road);
  $('#pause').onclick=e=>{
    const pause=e.currentTarget.ariaLabel==='Pause';
    e.currentTarget.ariaLabel=pause?'Resume':'Pause';
    write('#route',pause?'Paused':run.route);
    $('#finish').hidden=pause;
  };
  drawHills=makeHills(samples,i);
  drawHills();
  return minutes(run.startMinutes+seconds/60);
}

// A thin translucent fan folds across each side, passing behind the sphere.
function air(c,phase=0,reveal=1){
  c.setTransform(3,0,0,3,0,0);
  const mist=c.createRadialGradient(191,219,55,191,219,200);
  mist.addColorStop(0,'#89d5a65c');
  mist.addColorStop(.66,'#a0ddb41e');
  mist.addColorStop(1,'#cfebd300');
  c.fillStyle=mist;c.fillRect(0,0,393,443);
  c.save();c.globalAlpha*=reveal;
  for(let i=0;i<=90;i++){
    const u=i/90;
    const wind=16*Math.sin(phase+2*u)-16*Math.sin(2*u);
    c.strokeStyle='rgba(7,84,54,'+(.036+.30*Math.pow(Math.abs(Math.cos(Math.PI*u)),14))+')';
    c.lineWidth=.55;
    c.beginPath();
    c.moveTo(-4,197+68*u+wind);
    c.bezierCurveTo(45,219+46*u-wind,62,149+38*u+wind,147,195+68*u);
    c.bezierCurveTo(262,297-116*u,303,149+108*u-wind,397,170+72*u+wind);
    c.stroke();
  }
  c.restore();
}
let animation,orb;
function startOrb(){
  cancelAnimationFrame(animation);
  if($('#ask').hidden)return;
  orb??=createOrb();
  const c=$('#air').getContext('2d'),dot=$('#stop').getContext('2d');
  c.resetTransform();c.clearRect(0,0,1179,2556);
  air(c);
  let last=-Infinity;
  const start=performance.now();
  function frame(now){
    if(now-last>=40){
      last=now;
      const phase=(now-start)*.00051;
      orb(c,196.5,218,125,3,true,phase);
      orb(dot,50,50,50,3,false,phase);
    }
    if(!motion.matches)animation=requestAnimationFrame(frame);
  }
  frame(start);
}

function setAsk({forecast,recovery,week}){
  write('#weather',forecast.description);
  write('#temperature',forecast.now+'°F');
  write('#recovery',recovery.score+'%');
  write('#week',week.miles.toFixed(1));
  for(const choice of document.querySelectorAll('#choices button')){
    choice.onclick=()=>{
      for(const b of choice.parentElement.children)b.ariaPressed=String(b===choice);
      write('#word',choice.textContent);
      fitWord();
    };
  }
}
function fitWord(){
  const title=$('h1');
  title.style.fontSize='170px';
  const width=$('#word').getBoundingClientRect().width+170*.222;
  title.style.fontSize=Math.min(170,170*337/width)+'px';
}
function fitMetrics(){
  const metrics=[...document.querySelectorAll('#top dd')];
  for(const m of metrics)m.style.fontSize='86px';
  const widest=Math.max(...metrics.map(el=>el.getBoundingClientRect().width));
  for(const m of metrics)m.style.fontSize=Math.min(86,86*151/widest)+'px';
}
window.ready=Promise.all([
  fetch('run.json').then(r=>r.json()),
  document.fonts.load('500 80px Geist'),
  document.fonts.load('italic 400 19px "STIX Two Text"')
]).then(([run])=>{
  const time=setLive(run);
  setAsk(run);
  const showReport=setupReports(run);
  function show(){
    if(location.hash==='#take'&&!motion.matches){
      cancelAnimationFrame(animation);
      return playTake(run,time);
    }
    if(window.seekTake){location.reload();return}
    const live=location.hash==='#live',report=['#route','#summary'].includes(location.hash);
    $('#plan').hidden=location.hash!=='#route';
    $('#recap').hidden=location.hash!=='#summary';
    $('#live').hidden=!live;$('#ask').hidden=live||report;
    write('time',live?time:minutes(run.startMinutes));
    if(report)showReport(location.hash);
    else if(live)fitMetrics();else fitWord();
    startOrb();
  }
  addEventListener('hashchange',show);
  motion.addEventListener('change',startOrb);
  show();
});
