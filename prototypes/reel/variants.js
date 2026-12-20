'use strict';
// Static camera studies. Coordinates on the source leaf use a 1050 × 1107 grid.
// The petiole (493,768) is the registration point for every crop.
function photograph(x,y,rotation,scale,draw,aspect=1){
  c.save();
  c.translate(x,y);c.rotate(rotation);c.scale(scale*aspect,scale);c.translate(-493,-768);
  c.drawImage(leaf,0,0,1050,1107);
  // Continue the stem beyond the bottom trim at the smaller scales.
  c.drawImage(leaf,0,3130,3225,270,0,1019,1050,420);
  if(draw)draw();
  c.restore();
}
function bead(x,y,r){
  c.save();
  c.translate(x,y);c.scale(r,r);
  c.globalCompositeOperation='color-dodge';
  const light=c.createRadialGradient(0,0,0,0,0,5.6);
  light.addColorStop(0,'#ecf7b7e8');light.addColorStop(.1,'#d1ef88d6');
  light.addColorStop(.29,'#c2ef7062');light.addColorStop(1,'#889a1200');
  rect(-6,-6,12,12,light);
  c.globalCompositeOperation='screen';
  c.rotate(.35);c.scale(.62,1.3);
  const centre=c.createRadialGradient(0,0,0,0,0,2.2);
  centre.addColorStop(0,'#fffdebe8');centre.addColorStop(.28,'#f3fd9f9b');centre.addColorStop(1,'#c4ec3100');
  rect(-3,-3,6,6,centre);
  for(const s of [-1,1]){
    c.save();c.scale(s,1);
    path('M0 .1 Q1.0 -.48 2.3 -.81 M.34 -.14 Q.63 -.5 .86 -1.19 M1.03 -.4 L1.56 -.32','#f8ffd06e',.081);
    c.restore();
  }
  c.restore();
}
function litVein(d,m=1){
  c.save();c.lineCap='round';c.globalCompositeOperation='screen';
  for(const [w,tint] of [[20,'#c9ee270e'],[11,'#bdeb372f'],[4,'#ebff7648'],[1.65,'#ffffbe']])path(d,tint,w*m);
  c.restore();
}
function numberText(value,x,y,h){
  // Equal digit advances and a constant 0.077 em gap on both sides of the point.
  for(const digit of value){
    if(digit==='.'){
      rect(x,y+h*.885,h*.107,h*.115,dark);x+=h*.184;
    }else{
      const width=digit==='1'?.396:.523;
      narrow(digit,x,y,width*h,h);
      x+=(width+.077)*h;
    }
  }
}
function distanceText(x,y){
  numberText('3.0',x,y,94);
  narrow('miles',x,y+101,157,76);
}
function pause(){
  rect(327,739,7,35,dark,1.8);rect(344,739,7,35,dark,1.8);
}
const variants={
  'distance-a'(){
    photograph(265,494,.095,.908,()=>{
      litVein('M493 768 C500 718 518 645 523 552 L526 430');
      for(const [x,y] of [[510,654],[521,583],[525,517],[526,430],[523,333],[518,277]]){
        c.beginPath();c.arc(x,y,3,0,2*PI);c.fillStyle='#f9ffdb';c.fill();
      }
      bead(526,430,8.6);
    });
    distanceText(23,623);
  },
  'distance-b'(){
    photograph(321,370,-.40,1.29,()=>{
      // Each tick branches where a secondary vein joins the central rib.
      const branches=['M500 731 Q450 720 413 710','M512 654 Q457 626 428 605',
        'M523 582 Q558 559 575 541','M525 517 Q487 486 468 461',
        'M527 437 Q560 410 567 383'];
      for(const [i,d] of branches.entries())path(d,i===2?'#faffb1':'#fffad699',i===2?1.4:.92);
      litVein('M493 768 Q515 672 523 582',.74);
      bead(523,582,6);
    });
    distanceText(23,628);
  },
  'go-a'(){
    photograph(283,525,.16,1.04,()=>{
      c.save();c.scale(2.18,1);
      bead(493/2.18,766,13);c.restore();
    },.46);
    narrow('Go',23,650,151,143);
    plantPoint(195,781,12,true);
    narrow('Easy',277,751,65,36);
  },
  'go-b'(){
    c.save();
    c.translate(-40,312);c.rotate(-.30);c.scale(2.55,2.55);c.translate(-205,-675);
    c.drawImage(leaf,0,0,1050,1107);c.restore();
    c.save();c.globalCompositeOperation='screen';
    field(70,545,235,'#fbffb795','#ffe46a00',393,852);c.restore();
    narrow('Go',22,646,167,153);
    plantPoint(210,787,11,true);
  },
  'live-a'(){
    photograph(241,476,-.12,.703,()=>veins(1.42/3,true));
    numberText('1.42',23,666,110);
    narrow('mi',24,788,26,20);
    pause();
  },
  'live-b'(){
    photograph(315,426,-.042,1.30,()=>{
      litVein('M493 768 C501 731 505 697 512 662 Q513 655 502 649 C425 608 358 551 316 492',.68);
      bead(316,492,6.8);
    });
    numberText('1.42',23,641,132);
    narrow('mi',25,788,26,20);
    pause();
  }
};
function variant(name){
  const control=document.querySelector('#pause');
  control.hidden=!name.startsWith('live-');
  control.setAttribute('aria-label','Pause');
  if(!Object.hasOwn(variants,name))return false;
  canvas.width=1179;canvas.height=2556;canvas.removeAttribute('data-study');
  c.scale(3,3);c.imageSmoothingQuality='high';
  rect(0,0,393,852,'#fff');
  variants[name]();
  canvas.setAttribute('aria-label',name.startsWith('distance')?'3.0 miles':
    name.startsWith('go')?'Go.':'1.42 miles. Pause.');
  return true;
}
document.querySelector('#pause').onclick=event=>{
  const button=event.currentTarget,paused=button.getAttribute('aria-label')==='Pause';
  button.setAttribute('aria-label',paused?'Resume':'Pause');
  rect(323,735,34,43,'white');
  if(paused){c.fillStyle=dark;c.fill(new Path2D('M329 740L354 756L329 772Z'))}
  else pause();
};
