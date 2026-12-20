'use strict';
// Static artboards. Use #ask, #distance, #route, #go or #live.
// ?study selects the original 540 × 304 composition for overlay inspection.
const canvas=document.querySelector('canvas'), c=canvas.getContext('2d');
const orb=createOrb();
const leaf=new Image();
leaf.src='monstera.jpg';
let lightPhase=0,drifting=false;
const testBarlow=new URLSearchParams(location.search).has('barlow');
const names=['ask','distance','route','go','live'];
const paper='#faf6f6',dark='#08070a';
const {PI,sin,cos,exp,abs,pow}=Math;
const mix=(a,b,t)=>a+(b-a)*t;
function rect(x,y,w,h,fill,r=0){
  c.fillStyle=fill;c.beginPath();c.roundRect(x,y,w,h,r);c.fill();
}
function path(d,color,width=1){
  c.strokeStyle=color;c.lineWidth=width;c.stroke(new Path2D(d));
}
function field(x,y,r,inside,outside,w,h){
  const grad=c.createRadialGradient(x,y,0,x,y,r);
  grad.addColorStop(0,inside);grad.addColorStop(1,outside);
  rect(0,0,w,h,grad);
}
// Fit the actual ink extents, not the font's em square.
function ink(s,x,y,w,h,color,weight=510,tracking=-.065,family='Grotesk'){
  c.save();c.font=weight+' 120px '+family;c.letterSpacing=tracking*120+'px';
  const m=c.measureText(s);
  c.translate(x,y);
  c.scale(w/(m.actualBoundingBoxRight+m.actualBoundingBoxLeft),h/(m.actualBoundingBoxAscent+m.actualBoundingBoxDescent));
  c.fillStyle=color;c.fillText(s,m.actualBoundingBoxLeft,m.actualBoundingBoxAscent);
  c.restore();
}
function narrow(s,x,y,w,h,color='#080808'){
  ink(s,x,y,w,h,color,testBarlow?400:405,-.045,testBarlow?'Barlow':'Archivo');
}
function plantPoint(x,y,r,lit=false) {
  c.save();
  c.beginPath();c.arc(x,y,r,0,PI*2);c.clip();
  if(lit){
    c.drawImage(leaf,1290+14*sin(lightPhase),1810,285,285,x-r,y-r,r*2,r*2);
    c.globalCompositeOperation='screen';
    const light=c.createLinearGradient(x-r*.7,y+r,x+r*.7,y-r);
    light.addColorStop(0,'#a1dc2944');light.addColorStop(.49,'#356c1400');light.addColorStop(1,'#c2fb4c80');
    rect(x-r,y-r,r*2,r*2,light);
    c.globalAlpha=.13+.04*sin(lightPhase);
    orb(c,x,y,r,1,r>25);
  }else c.drawImage(leaf,1390,1800,450,450,x-r,y-r,r*2,r*2);
  c.restore();
}
// Trace in native photographic coordinates, before the camera crop. Each
// curve goes around the fenestration and rejoins the petiole at (493,768).
function veins(progress=1,remaining=false){
  const d='M493 768 C501 731 505 697 512 662 Q513 655 502 649 C404 597 326 529 289 448 Q264 393 286 350 Q299 328 312 316 C298 409 352 492 420 518 C444 527 454 510 442 492 C397 449 363 384 340 283 Q388 227 480 189 C527 252 528 374 526 487 C525 578 517 666 493 768 Z';
  c.save();c.lineJoin='round';c.lineCap='round';c.globalCompositeOperation='screen';
  const curve=document.createElementNS('http://www.w3.org/2000/svg','path');
  curve.setAttribute('d',d);
  const len=curve.getTotalLength();
  if(remaining){
    path(d,'#d8ff9e55',1.45);
    c.setLineDash([1,5]);path(d,'#fbffd6ab',1.7);
  }
  c.setLineDash([len*progress,len+1]);
  for(const [width,color] of [[26,'#8be91b0a'],[15,'#a3e43218'],[8,'#d6fd473d'],[4,'#edff875c']])path(d,color,width);
  const g=c.createLinearGradient(280,360,530,670);
  for(const [stop,color] of [[0,'#ffe282'],[.27,'#fdffe5'],[.56,'#d9ed72'],[.9,'#fff7b4'],[1,'#ffffe7']])g.addColorStop(stop,color);
  path(d,g,1.85);
  c.restore();
  if(progress>0&&progress<1){
    const tip=curve.getPointAtLength(progress*len);
    bead(tip.x,tip.y,remaining?14:7);
  }
  for(const r of [8,4]){c.beginPath();c.arc(493,768,r,0,PI*2);c.fillStyle=r===8?'#fbffd0':dark;c.fill()}
}
function cover(routePage,progress=1,labels=1,point=true){
  rect(0,0,393,852,'white');
  c.save();
  if(!routePage){
    c.drawImage(leaf,-218,-164,1010,1065);
  }else{
    c.translate(241,476);c.rotate(-.12);c.scale(.703,.703);c.translate(-493,-768);
    c.drawImage(leaf,0,0,1050,1107);
    c.drawImage(leaf,0,3130,3225,270,0,1019,1050,318);
    veins(progress);
  }
  c.restore();
  // White stays white under screen blending. Only the transmitted light moves.
  c.save();c.globalCompositeOperation='screen';
  if(drifting)field(190+135*sin(lightPhase),292+112*cos(lightPhase),212,'#bbea382e','#cce76c00',393,584);
  c.restore();
  c.save();c.beginPath();c.rect(0,602,393*labels,250);c.clip();
  if(!routePage){
    narrow('Run',23,694,157,104);
    if(point)plantPoint(199,787,11);
  }else{
    narrow('Laurel',23,622,145,62);
    narrow('Loop',23,689,112,75);
    narrow('3.0',154,726,26,19);
    narrow('mi',185,726,18,19);
    narrow('Run',24,791,32,17);
    rect(24,815,32,1.7,dark);
    narrow('Ride',85,791,36,17,'#505450');
    narrow('Hike',150,791,36,17,'#505450');
  }
  c.restore();
}
function ask(study){
  if(!study)return cover(false);
  if(study){
    ink('W',145,109,105,84,dark,568);
    ink('a',247,129,58,65,dark,568);
    rect(309,109,13,12,dark);rect(309,130,13,63,dark);
    ink('t',328,116,39,77,dark,557);
    orb(c,383.5,183.5,9.3,0);
  }
}
const grain=document.createElement('canvas');
grain.width=grain.height=128;
{
  const gc=grain.getContext('2d'),dots=gc.createImageData(128,128);
  let seed=385;
  for(let i=0;i<dots.data.length;i+=4){
    seed=(Math.imul(seed,1664525)+1013904223)>>>0;
    dots.data.fill(seed>>>24,i,i+3);dots.data[i+3]=7;
  }
  gc.putImageData(dots,0,0);
}
function distance(study,stretch=1,roll=0,point=true){
  const [x,y,r,left]=study?[275.2,161,27.5,144]:[169+57*stretch,434,38,78];
  const fade=c.createLinearGradient(left,0,x,0);
  for(const [k,alpha] of [[0,0],[.16,.022],[.46,.115],[.65,.255],[.8,.56],[.97,.88],[1,.91]]){
    fade.addColorStop(k,study?'rgba(10,7,10,'+alpha+')':'rgba(44,101,3,'+alpha+')');
  }
  // A tapered wake with a shaded upper lip, overlaid by the hollow zero.
  c.save();
  c.beginPath();c.moveTo(x,y-r);
  c.lineTo(left+r*.7,y-r*.91);
  c.quadraticCurveTo(left-r*.06,y-r*.77,left,y);
  c.quadraticCurveTo(left,y+r*.84,left+r*.8,y+r*.91);
  c.lineTo(x,y+r);c.closePath();c.clip();
  rect(left,y-r,x-left,r*2,fade);
  const rim=c.createLinearGradient(0,y-r,0,y+r);
  for(const [k,a] of [[0,.74],[.039,.28],[.09,.08],[.23,0],[.80,0],[.94,.09],[1,.71]])rim.addColorStop(k,study?'rgba(8,7,10,'+a+')':'rgba(12,52,8,'+a+')');
  rect(left,y-r,x-left,2*r,rim);
  if(!study){c.scale(.5,.5);rect(left*2,(y-r)*2,(x-left)*2,4*r,c.createPattern(grain,'repeat'))}
  c.restore();
  if(study||point){
  c.fillStyle=dark;c.beginPath();c.ellipse(x,y,r*.975,r,0,0,2*PI);c.fill();
  c.fillStyle=paper;c.beginPath();c.ellipse(x,y,r*.627,r*.663,0,0,2*PI);c.fill();
  }
  if(study){
    ink('Sl',63,116,76,72,dark,505,-.071);
    ink('wer',305,134,162,54,dark,500,-.064);rect(467,175,13,12,dark);
  }else{
    if(point)plantPoint(x,y,r*.74,true);
    if(roll<1)narrow('3',22,365,54,107*(1-roll),dark);
    if(roll>0)narrow('4',22,472-107*roll,54,107*roll,dark);
    rect(83,460,12,12,dark);
    narrow('mi',277,365,94,107);
  }
}
// Behind the object the strands coalesce at one edge and spread at the other.
function strands(w,cy,scale,night){
  c.save();c.translate(w/2,cy);c.scale(scale,scale);
  for(let i=0;i<72;i++){
    const t=i/71;
    const g=c.createLinearGradient(-270,0,270,0);
    const a=.007+.15*pow(1-t,6)+.055*pow(t,9);
    const colors=night?['126,144,178','182,201,229','90,77,83','233,194,175']:
      ['134,164,195','56,100,140','131,156,183','67,113,151'];
    [0,.28,.66,1].forEach((k,j)=>g.addColorStop(k,'rgba('+colors[j]+','+a+')'));
    const p=new Path2D();
    p.moveTo(-287,night?51+t*11:38*t);
    p.bezierCurveTo(-176,-37+107*t,-167,4-27*t,-72,-12-12*t);
    p.bezierCurveTo(56,-10,67,-14,109,-27+45*t);
    p.bezierCurveTo(168,-72+92*t,186,13+16*t,289,19-4*t);
    c.lineWidth=.62;c.strokeStyle=g;c.stroke(p);
  }
  c.restore();
}
function selector(x,y,k,study){
  c.save();c.translate(x,y);c.scale(k,k);
  rect(-116,-13.5,78,27,'#222124',14);
  for(let i=-2;i<=2;i++){
    const h=[12,8,4][abs(i)];
    rect(-102+i*2.3,-h/2,1.2,h,'#fff',.6);
  }
  ink(study?'English':'Run',study?-88:-86,-5.4,study?38:23,study?12:10,'white',460,-.035);
  ink(study?'Français':'Ride',study?-23:-12,-5.2,study?47:25,study?12:10,dark,465,-.035);
  if(study){c.fillStyle=dark;c.font='12px sans-serif';c.fillText('日本語',59,5)}
  else ink('Hike',61,-5.2,26,10,dark,465,-.035);
  c.restore();
}
function route(study,w,h){
  if(!study)return cover(true);
  const y=study?125:368,x=w/2;
  field(x,y,study?242:339,study?'#cddff8':'#c9eedb',study?'#f4f7f9':'#f8f8f5',w,h);
  strands(w,y,study?1:1.31,false);
  orb(c,x,y,study?91.4:166,study?0:1,true);
  selector(x,study?260:617,study?1:1.34,study);
}
function go(study,w,h,point=true,opening=0){
  const y=study?124:368;
  strands(w,y,study?1:1.1,true);
  if(study){
    ink('Go',174,66,177,116,paper,466,-.072);
    orb(c,370,169,13,2);
  }else{
    narrow('G',59,260,112,215,'#fff');
    if(!opening)narrow('o',180,314,92,161,'#fff');
    if(point)plantPoint(308,449,25,true);
  }
  c.save();c.translate(w/2,study?255:628);
  const label=study?'[whispers]':'[easy]';
  c.font=study?'11.9px ui-monospace, Menlo, monospace':'18px Archivo';
  c.textAlign='center';c.fillStyle=paper;c.fillText(label,0,4);
  for(const side of [-1,1]){
    for(let i=0;i<34;i++){
      const x=(study?42:35)+i*(study?2.64:3.25);
      const amp=side<0?pow(Math.max(0,1-(i-12)**2/150),.6):exp(-i/7);
      const height=1.25+(side<0?13:5)*amp*(.72+.28*abs(sin(i*.82)));
      rect(x*side,-height/2,study?1:1.35,height,'#c3c5d8',.5);
    }
  }
  c.restore();
}
// Paired rails define the near and far sides of each fold. Draw a field of
// fine fibres between them. A narrow high-energy ridge and wider low-energy
// face share the same path rather than a blur or outline around the whole loop.
function silk(a,b,stops,ridge=.5,power=1){
  const gradient=c.createLinearGradient(0,0,540,0);
  for(const [k,color] of stops)gradient.addColorStop(k,color);
  const N=244;
  c.save();c.globalCompositeOperation='lighter';c.strokeStyle=gradient;c.lineWidth=.65;
  for(let i=0;i<=N;i++){
    const t=i/N,rail=a.map((v,j)=>mix(v,b[j],t));
    const bright=exp(-(((t-ridge)/.14)**2));
    const soft=exp(-(((t-ridge)/.58)**2));
    const density=.20+.8*soft;
    c.globalAlpha=power*(.006+.076*bright+.048*density)*(.75+.25*cos(i*1.76));
    const p=new Path2D();p.moveTo(rail[0],rail[1]);
    for(let j=2;j<rail.length;j+=6)p.bezierCurveTo(...rail.slice(j,j+6));
    c.stroke(p);
  }
  c.restore();
}
const spectrum=[[0,'#a52515'],[.16,'#ef784f'],[.32,'#fbe2d3'],[.49,'#c0d3ff'],[.66,'#6f83f5'],[.82,'#ba99ec'],[1,'#fa5632']];
function opening(){
  silk([43,115,115,179,75,31,195,56,236,61,249,111,285,116,341,134,334,143,437,112],
       [43,115,71,151,87,122,160,128,240,135,237,127,271,153,320,198,333,195,357,205],spectrum,.96,.94);
  silk([105,101,129,42,170,29,262,111,298,120,306,142,401,122],
       [99,147,91,93,147,145,244,134,292,127,323,146,403,120],spectrum,.86,.23);
  silk([246,138,287,140,319,137,365,132,397,124,421,118,440,112],
       [246,138,260,233,317,212,345,191,373,165,346,125,440,112],spectrum,.06,.58);
  for(let i=-13;i<=13;i++)rect(269+i*3.45,151.3,1.2,1.2,i===0?'#ff4c35':'#c7c8e1',.6);
}
function loop(phase=0) {
  // In phone coordinates the open fold returns underneath the distance.
  c.save();c.translate(-12,177);c.scale(.788,.788);
  const green=[[0,'#f16e23'],[.15,'#ffc477'],[.39,'#fcffc6'],[.58,'#a5da4c'],[.82,'#58ac16'],[1,'#ffc049']];
  silk([54,290,106,134,83,86,246,84,376,86,360,38,449,172,471,216,481,241,486,256],
       [54,290,115,198,126,208,254,174+13*sin(phase),376,156,354,79,436,175,465,222,470,244,486,256],green,.78+.12*sin(phase),1.65);
  silk([486,256,532,314,461,391,400,428,360,452,303,498,227,488,133,473,84,382,54,290],
       [486,256,491,313,450,358,373,365,317,370,306,441,237,446+11*sin(phase),157,447,105,417,54,290],green,.18+.13*sin(phase),1.65);
  c.restore();
  plantPoint(370.97,378.73,12,true);
}
function figures(value){
  // Fixed advances for the three digits. The decimal has its own narrower cell.
  const [one,ten,hundred]=value.toFixed(2).replace('.','');
  for(const [i,digit] of [one,ten,hundred].entries()){
    const width=digit==='1'?39:50;
    narrow(digit,[126,202,262][i]-width/2,350,width,97,'#fff');
  }
  rect(157,435,11,12,'white');
}
function live(study,w,h,value=1.42,phase=0){
  field(w/2,study?152:400,study?178:260,'#11111d',dark,w,h);
  if(study){opening();return}
  loop(phase);
  figures(value);
  narrow('mi',187,465,19,17,'#fff');
  // 64 pt pause target with a 24 pt glyph. No surrounding button chrome.
  rect(185,696,7,31,paper,2);rect(201,696,7,31,paper,2);
}
function paint(shot,study=false){
  const w=study?540:393,h=study?304:852;
  canvas.width=w*3;canvas.height=h*3;
  canvas.toggleAttribute('data-study',study);
  c.scale(3,3);c.imageSmoothingQuality='high';
  rect(0,0,w,h,shot>=3?dark:study?paper:'#fff');
  if(shot===1)distance(study);
  else [ask,distance,route,go,live][shot](study,w,h);
  canvas.setAttribute('aria-label',['Run.','3.0 miles','Laurel Loop, 3.0 miles. Run, Ride, Hike','Go. Easy effort','1.42 miles. Pause.'][shot]);
}
function select(){
  if(typeof variant==='function' && variant(location.hash.slice(1)))return;
  paint(Math.max(0,names.indexOf(location.hash.slice(1))),new URLSearchParams(location.search).has('study'));
}
window.ready=Promise.all([document.fonts.load('510 120px Grotesk'),document.fonts.load('405 120px Archivo'),
  document.fonts.load('400 120px Barlow'),leaf.decode()]).then(()=>{
  select();
  window.addEventListener('hashchange',select);
  window.addEventListener('keydown',event=>{
    if(/^[1-5]$/.test(event.key))location.hash=names[Number(event.key)-1];
  });
});
