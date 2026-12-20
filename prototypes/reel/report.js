'use strict';
const canvas=document.querySelector('canvas'),c=canvas.getContext('2d');
const black='#0b100d',green='#075734',warm='#c93f15',gray='#46534b',rule='#aebbb3',W=393,H=852;
let run,rows,step,at,total,paused=false,current;
const leaf=new Image();leaf.src='monstera.jpg';
const digits=n=>String(Math.floor(n)).padStart(2,'0');
const duration=s=>Math.floor(Math.round(s)/60)+':'+digits(Math.round(s)%60);
const clock=m=>(Math.floor(m/60)%12||12)+':'+digits(Math.floor(m)%60);
function metrics(a,b){
  const intervals=rows.slice(a+1,b+1);
  const miles=(b-a)*step;
  const time=intervals.reduce((sum,r)=>sum+r[1]*step,0);
  const heart=intervals.reduce((sum,r)=>sum+r[2]*r[1]*step,0)/time;
  const climb=intervals.reduce((sum,r,i)=>sum+Math.max(0,r[0]-rows[a+i][0]),0);
  return {miles,time:Math.round(time),pace:time/miles,heart:Math.round(heart),climb:Math.round(climb)};
}
function label(str,x,y,size=17,weight=410,color=black,align='left',tracking=.002){
  c.font=weight+' '+size+'px Archivo';c.letterSpacing=tracking*size+'px';
  c.textAlign=align;c.fillStyle=color;c.fillText(String(str),x,y);
}
function right(str,x,y,size=17,weight=450,color=black){label(str,x,y,size,weight,color,'right')}
function box(x,y,w,h,color){c.fillStyle=color;c.fillRect(x,y,w,h)}
function bar(y,x=22,end=371,color=rule,width=.7){box(x,y,end-x,width,color)}
function stroke(d,color=black,w=1){
  c.strokeStyle=color;c.lineWidth=w;c.lineCap='round';c.lineJoin='round';
  c.stroke(typeof d==='string'?new Path2D(d):d);
}
function disk(x,y,r,color){c.fillStyle=color;c.beginPath();c.arc(x,y,r,0,2*Math.PI);c.fill()}
function control(name,x,y,w,h,fn,url){
  const el=document.createElement(url?'a':'button');
  el.style.cssText='left:'+x/W*100+'%;top:'+y/H*100+'%;width:'+w/W*100+'%;height:'+h/H*100+'%';
  el.setAttribute('aria-label',name);if(fn)el.onclick=fn;
  if(url){el.href=url;el.target='_blank';el.rel='noopener noreferrer'}
  document.querySelector('main').append(el);
}
function base(time,desc){
  document.querySelectorAll('main button, main a').forEach(el=>el.remove());
  c.setTransform(3,0,0,3,0,0);box(0,0,W,H,'white');
  canvas.setAttribute('aria-label',desc);
  label(clock(time),50,33,18,620);
  for(let i=0;i<4;i++)box(288+i*4.6,31-i*2.4,3.2,3.6+i*2.4,black);
  stroke('M312 25Q319 19 326 25M314.7 28Q319 24 323.3 28M317.6 31Q319 29.7 320.4 31',black,2.1);
  stroke('M335 22H351Q354 22 354 25V31Q354 34 351 34H335Q332 34 332 31V25Q332 22 335 22ZM356 26V30',black);
  box(334,24,18,8,black);box(130,838,133,4.6,black);
}
function hero(str,x,baseline,size,tracking=-.049){
  label(str,x,baseline,size,408,black,'left',tracking);
  return x+c.measureText(str).width;
}
function extent(arr){return [Math.min(...arr),Math.max(...arr)]}
function heightAt(heights,u){
  const n=u*(heights.length-1),i=Math.floor(n);
  return heights[i]+((heights[i+1]??heights[i])-heights[i])*(n-i);
}
// A stack of tightly spaced relief lines gives the hill depth. Every line uses
// the same measured horizontal axis. The orange rule lands on the live sample.
function elevation(y,h,index,full=false){
  const values=rows.map(r=>r[0]),[min,max]=extent(values);
  const surface=values.map(v=>y+h-12-(h-21)*(v-min)/(max-min));
  const marker=index/(rows.length-1)*W;
  for(let j=0;j<=52;j++){
    const t=j/52,p=new Path2D();
    surface.forEach((v,i)=>{
      const x=W*i/(rows.length-1),height=v+(y+h-v)*(1-Math.pow(1-t,1.55));
      if(!i)p.moveTo(x,height);else p.lineTo(x,height);
    });
    stroke(p,'rgba(12,91,50,'+(j===0?.82:.12+.13*(1-t))+')',j===0?1.35:.58);
    c.save();c.beginPath();c.rect(0,y,marker,h+1);c.clip();
    stroke(p,'rgba(0,87,47,'+(j===0?1:.38+.55*(1-t))+')',j===0?2.4:1.04);c.restore();
  }
  bar(y+h,0,W,green);
  for(let mile=0;mile<=3;mile++){
    const x=mile*W/3;box(x,y+h,1,5,gray);
    label(mile===3?'3 mi':String(mile),mile===0?21:mile===3?371:x,y+h+22,15,450,gray,mile===0?'left':mile===3?'right':'center');
  }
  if(!full){
    const cy=surface[index];
    box(marker-.8,y-2,1.6,h+3,warm);disk(marker,cy,6,'white');disk(marker,cy,4,warm);
    label(Math.round(values[index])+' ft',marker+7,y+9,15,570,warm);
  }
}
function pair(y,l,v,r,z){
  bar(y-23);
  label(l,22,y,17,410,gray);right(v,177,y,19,535);
  label(r,204,y,17,410,gray);right(z,371,y,19,535);
}
function bigMetric(value,x,baseline,width){
  c.save();c.textAlign='left';c.font='415 144px Archivo';c.letterSpacing='-4.896px';
  const ink=c.measureText(value);
  c.translate(x,baseline);
  c.scale(width/(ink.actualBoundingBoxLeft+ink.actualBoundingBoxRight),1);
  label(value,ink.actualBoundingBoxLeft,0,144,415,black,'left',-.034);
  c.restore();
}
function silkHills(){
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
  for(const [x,col] of [[0,'#76aa47'],[.19,'#046643'],[.39,'#003b25'],[.49,'#0c582f'],[.67,'#7baf4f'],[.87,'#288050'],[1,'#b9ce6b']])palette.addColorStop(x,col);
  // Wind displacement is perpendicular to the course. The red rule never
  // shifts horizontally and the secondary folds collapse at contact.
  for(let i=0;i<=106;i++){
    const u=i/106,p=new Path2D();
    for(let x=0;x<=W;x++){
      const d=x-marker,free=1-Math.exp(-Math.pow(d/45,2));
      const h=u<.5?mix(layers[0][x],layers[1][x],u*2):mix(layers[1][x],layers[2][x],u*2-1);
      const sweep=18*Math.sin(x*.033-u*3.7)+10*Math.sin(x*.057+u*5.2);
      const y=ground-h*(1.65-u*.83)+free*(u*19+sweep+12*Math.sin(u*4.6-x*.022));
      if(x===0)p.moveTo(x,y);else p.lineTo(x,y);
    }
    c.globalAlpha=.049+.24*Math.pow(Math.cos(u*4.7+.2),6);
    stroke(p,palette,.76);
  }
  c.globalAlpha=1;
  box(marker-.8,ground-24,1.6,75,warm);
  disk(marker,ground,5.4,'white');disk(marker,ground,3.6,warm);
  label(Math.round(profile[at])+' ft',marker+8,ground+47,15,520,warm);
  // Crop marks for the incoming transparent render. No placeholder athlete.
  const a=ground-260;
  stroke('M88 '+(a+12)+'v-12h12 M272 '+a+'h12v12 M88 462v12h12 M272 474h12v-12','#9ca89f',.8);
  label('Runner · 260 pt',marker,345,15,420,gray,'center');
}
function live(){
  const now=metrics(0,at),sample=rows[at],left=total.miles-now.miles;
  const eta=run.startMinutes+(now.time+now.pace*left)/60;
  const zone=run.zones.filter(b=>sample[2]>=b).length;
  base(run.startMinutes+now.time/60,'Live, '+now.miles+' miles, '+duration(now.time)+', '+duration(sample[1])+' per mile');
  disk(26,71,4.2,paused?warm:green);label(paused?'Paused':run.route,38,77,19,500);
  right('Finish '+clock(eta)+' am',371,77,17,475,green);
  bigMetric(now.miles.toFixed(2),21,189,159);
  bigMetric(duration(sample[1]),207,189,165);
  label('Distance · mi',22,212,17,450,gray);
  label('Current pace · min/mi',207,212,17,450,gray);
  silkHills();
  pair(573,'Elapsed',duration(now.time),'Heart rate',sample[2]+' bpm · Z'+zone);
  pair(605,'Avg. pace',duration(now.pace)+' /mi','Climb',now.climb+' ft');
  pair(637,'Remaining',left.toFixed(2)+' mi','Cadence',sample[3]+' spm');
  bar(650,22,371,black,1);
  stroke('M26 719V699Q26 691 34 691H54M44 681L54 691L44 701',green,3.5);
  label(run.turn.direction+' in '+run.turn.feet+' ft',72,701,35,515,black,'left',-.014);
  label(run.turn.road,73,726,19,410,gray);
  disk(339,699,32,green);
  if(paused){c.fillStyle='white';c.fill(new Path2D('M332 687L351 699L332 711Z'))}
  else {box(331,688,5,22,'white');box(342,688,5,22,'white')}
  control(paused?'Resume':'Pause',306,666,66,66,()=>{paused=!paused;live()});
  bar(757);
  label('Live',22,796,20,560,green);bar(805,22,51,green,2);
  label('Splits',88,796,20,430,gray);label('Map',166,796,20,430,gray);
  control('Splits',68,758,78,58,()=>screen('summary'));
  mapLink(150,758,73,58);
}
function mapLink(x,y,w,h){
  const url='https://maps.apple.com/?q='+encodeURIComponent(run.park+', '+run.city);
  control('Open '+run.park+' in Maps',x,y,w,h,null,url);
}
function smallLeaf(){
  c.save();c.beginPath();c.rect(0,54,W,240);c.clip();
  c.translate(307,206);c.rotate(.18);c.scale(.255,.255);c.translate(-493,-768);
  c.drawImage(leaf,0,0,1050,1107);
  const loop='M493 768 C501 731 505 697 512 662 Q513 655 502 649 C404 597 326 529 289 448 Q264 393 286 350 Q299 328 312 316 C298 409 352 492 420 518 C444 527 454 510 442 492 C397 449 363 384 340 283 Q388 227 480 189 C527 252 528 374 526 487 C525 578 517 666 493 768 Z';
  c.globalCompositeOperation='screen';
  stroke(loop,'#d3f64046',17);stroke(loop,'#ffffb0',5.2);disk(493,768,10,'white');
  c.restore();
}
function route(){
  const minutes=total.miles*run.plannedPace/60;
  const slopes=rows.slice(1).map((s,i)=>(s[0]-rows[i][0])/(5280*step)*100);
  const steep=Math.max(...slopes),where=(slopes.indexOf(steep)+1)*step;
  base(run.startMinutes,run.route+', '+total.miles+' miles. '+minutes+' minutes. '+total.climb+' feet uphill.');
  smallLeaf();
  label(run.park,22,85,18,485,green);
  const words=run.route.split(' ');
  hero(words[0],17,160,93);hero(words[1],17,230,93);
  label(total.miles.toFixed(1)+' mi',23,280,31,505);
  label(minutes+' min',123,280,31,505);
  right('Map',346,280,20,520,green);
  stroke('M355 279L369 265M357 265H369V277',green,1.7);mapLink(295,243,90,49);
  bar(297,22,371,black,1);
  label(total.climb+' ft of climb',22,321,18,525);
  right('Steepest '+steep.toFixed(1)+'% at '+where.toFixed(1)+' mi',371,321,16,445,gray);
  elevation(329,122,rows.length-1,true);
  pair(512,'Surface',run.surface.split(',')[0],'Shade',run.shadePercent+'%');
  pair(545,'Water',run.water,'Restrooms',run.restrooms.replace(' and mile ',' + ')+' mi');
  pair(578,'Clear',run.forecast.now+'–'+run.forecast.end+'°F','Finish',clock(run.startMinutes+minutes)+' am');
  bar(596,22,371,black,1);
  label('Other routes',22,627,24,490);
  right('Miles',216,627,15,420,gray);right('Time',294,627,15,420,gray);right('Climb',371,627,15,420,gray);
  run.alternates.forEach((alt,i)=>{
    const y=663+i*36;bar(y-24);
    label(alt.name,22,y,19,470);right(alt.miles.toFixed(1),216,y,18);
    right(alt.minutes+' min',294,y,18);right(alt.climb+' ft',371,y,18);
  });
  bar(723,22,371,black,1);
  label('Start run',21,789,47,490,green,'left',-.035);
  disk(339,774,32,green);
  c.fillStyle='white';c.fill(new Path2D('M332 761L352 774L332 787Z'));
  control('Start run',18,731,358,87,()=>screen('live'));
}
function comparisonChart(index){
  const sx=W*index/(rows.length-1);
  const channels=[
    ['Pace',1,green,duration(rows[index][1])+' /mi'],
    ['Heart rate',2,black,rows[index][2]+' bpm'],
    ['Climb',0,green,metrics(0,index).climb+' ft']
  ];
  const gains=[0];
  for(let i=1;i<rows.length;i++)gains.push(gains[i-1]+Math.max(0,rows[i][0]-rows[i-1][0]));
  for(const [j,[title,col,color,value]] of channels.entries()){
    const y=330+j*87;
    label(title,22,y,16,490,gray);right(value,371,y,17,550);
    const a=col===0?gains:rows.map(s=>s[col]);
    const [lo,hi]=extent(a);
    const heights=a.map(v=>y+65-56*(col===1?(hi-v):(v-lo))/(hi-lo));
    for(let i=0;i<=22;i++){
      const p=new Path2D(),t=i/22;
      heights.forEach((h,n)=>{
        const b=h+(y+71-h)*(1-Math.pow(1-t,1.35));
        if(n)p.lineTo(n*W/(heights.length-1),b);else p.moveTo(0,b);
      });
      c.globalAlpha=i===0?1:.77-.52*t;stroke(p,color,i===0?1.65:.84);
    }
    c.globalAlpha=1;
    bar(y+71,0,W,rule,.5);
    disk(sx,heights[index],5.6,'white');disk(sx,heights[index],3.8,warm);
  }
  box(sx-.75,335,1.5,240,warm);
  label((index*step).toFixed(2)+' mi',Math.max(101,Math.min(285,sx)),330,15,570,warm,'center');
  for(let i=0;i<4;i++)label(i===3?'3 mi':i,i===0?22:i===3?371:W*i/3,593,14,455,gray,i===0?'left':i===3?'right':'center');
}
// Round cumulative boundaries so the displayed zone totals sum to the finish time.
function zones(){
  const bins=run.zones.map(()=>0);
  for(const sample of rows.slice(1)){
    const i=run.zones.filter(b=>sample[2]>=b).length-1;
    bins[i]+=sample[1]*step;
  }
  let cumulative=0;
  return bins.map((value,index)=>{
    const start=Math.round(cumulative);cumulative+=value;
    return {zone:index+1,seconds:Math.round(cumulative)-start};
  });
}
function summary(index=at){
  base(run.startMinutes+total.time/60,run.route+' complete, '+total.miles.toFixed(1)+' miles in '+duration(total.time));
  label(run.route,22,78,19,520,green);right(total.miles.toFixed(2)+' miles',371,78,19,510);
  hero(duration(total.time),17,156,101,-.043);
  right(duration(total.pace)+' /mi',371,125,25,500);right(total.heart+' bpm',371,153,20,450,gray);
  bar(172,22,371,black,1);
  label('Mile',22,193,16,470,gray);right('Split',236,193,16,470,gray);
  right('BPM',301,193,16,470,gray);right('Climb',371,193,16,470,gray);
  const splits=[0,1,2].map(i=>metrics(i/step,(i+1)/step));
  const best=Math.min(...splits.map(s=>s.time));
  splits.forEach((s,i)=>{
    const y=223+i*30;
    const gain=metrics(0,(i+1)/step).climb-metrics(0,i/step).climb;
    bar(y-21);label(i+1,22,y,18,500);
    const width=98*best/s.time;
    for(let k=0;k<7;k++)bar(y-12+1.4*k,47,47+width,s.time===best?green:'#739781',.95);
    if(s.time===best)label('Best',153,y,15,535,green);
    right(duration(s.time),236,y,19,550,s.time===best?green:black);
    right(s.heart,301,y,18);right(gain+' ft',371,y,18);
  });
  bar(298,22,371,black,1);comparisonChart(index);
  bar(608);label('Heart rate zones',22,631,17,515);
  let x=22;
  const active=zones().filter(z=>z.seconds>0);
  active.forEach(({zone,seconds},i)=>{
    const width=349*seconds/total.time;
    box(x,642,width-1,6,[gray,'#8cbca2',green,black,warm][zone-1]);x+=width;
    right('Z'+zone+'  '+duration(seconds),371-(active.length-1-i)*73,631,15,495);
  });
  label('Effort',22,679,17,540);
  label(Math.round(run.usualPace-total.pace)+' sec/mi faster than usual at '+(run.usualHeart-total.heart)+' bpm less',102,679,17,435);
  bar(693);
  label('Tomorrow',22,720,17,540);
  label('Walk 20 minutes to recover after your',102,720,17,440);
  label('fastest mile in the final stretch.',102,741,17,440);
  bar(761,22,371,black,1);
  label('Share',22,800,23,495);right('Done',371,800,24,565,green);
  control('Share run',12,766,94,55,async()=>{
    const title=run.route+' · '+total.miles.toFixed(2)+' mi · '+duration(total.time);
    const file=new File([await new Promise(done=>canvas.toBlob(done))],'cursive-run.png',{type:'image/png'});
    if(navigator.canShare?.({files:[file]})){
      try{await navigator.share({title,files:[file]})}catch(error){if(error.name!=='AbortError')throw error}
    }else{
      const link=document.createElement('a');link.download=file.name;link.href=URL.createObjectURL(file);
      link.click();setTimeout(()=>URL.revokeObjectURL(link.href),1000);
    }
  });
  control('Done',286,766,98,55,()=>screen('ask'));
}
function ask(){
  const weather=run.forecast,recovery=run.recovery;
  base(run.startMinutes,'Run. '+weather.now+' degrees and clear, best time '+weather.bestHour+'.');
  c.save();
  c.beginPath();c.rect(0,50,393,397);c.clip();
  c.translate(334,246);c.rotate(-1.46);c.scale(.633,.633);c.translate(-493,-768);
  c.drawImage(leaf,0,0,1050,1107);c.restore();
  const end=hero('Run',16,536,140,-.047);
  disk(end+13,526,9.7,green);
  right(weather.now+'°F',371,480,49,430);
  right(weather.description+' · '+weather.wind+' mph wind',371,507,18,440);
  right('Best '+weather.bestHour,371,535,20,535,green);
  bar(555,22,371,black,1);
  const facts=[
    ['Recovery',recovery.score+'%','Sleep '+recovery.sleep],
    ['Resting heart rate',recovery.restingBpm+' bpm','Usual '+recovery.usualBpm+' bpm'],
    ['This week',run.week.miles+' mi','Usual '+run.week.usual+' mi'],
    ['Next event',run.nextEvent,clock(run.eventMinutes)+' am']
  ];
  facts.forEach(([title,val,detail],i)=>{
    const y=585+39*i;
    if(i)bar(y-26);
    label(title,22,y,18,435,gray);label(val,171,y,20,530,i===0?green:black);right(detail,371,y,17,460);
  });
  bar(725,22,371,black,1);
  label('Find route',21,793,49,480,green,'left',-.035);
  disk(339,776,32,green);stroke('M325 776H353M342 765L353 776L342 787','white',2.7);
  control('Find route',16,733,364,84,()=>screen('route'));
}
function screen(name){
  const screens={live,route,summary,ask};
  current=name;
  (screens[name]||live)();
}
function scrub(e){
  const bounds=canvas.getBoundingClientRect();
  const n=Math.round((e.clientX-bounds.left)/bounds.width*(rows.length-1));
  summary(Math.max(1,Math.min(rows.length-1,n)));
}
canvas.addEventListener('pointerdown',e=>{
  const bounds=canvas.getBoundingClientRect(),y=(e.clientY-bounds.top)/bounds.height*H;
  if(current==='summary'&&y>=300&&y<=600){canvas.setPointerCapture(e.pointerId);scrub(e)}
});
canvas.addEventListener('pointermove',e=>{if(canvas.hasPointerCapture(e.pointerId))scrub(e)});
window.ready=Promise.all([fetch('run.json').then(response=>response.json()),document.fonts.load('410 20px Archivo'),leaf.decode()]).then(([data])=>{
  run=data;rows=run.samples;at=run.liveSample;step=run.milesPerSample;total=metrics(0,rows.length-1);
  screen(location.hash.slice(1));window.onhashchange=()=>screen(location.hash.slice(1));
});
