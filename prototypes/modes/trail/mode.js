import {label,circle} from '../../reel/engine.js';
const trail={
  id:'trail',name:'Trail',title:'North Ridge',status:'Demo',cue:'Ridge in 0.8 mi',detail:'Turn left in 400 ft',
  palette:{paper:'#e1e5cc',ink:'#172b1b',muted:'#455538',accent:'#8f3217',now:'#f44426',control:'#f5f2dd',symbol:'#14281b'},
  heroes:[['1,240','Climb · ft'],['10:42','Effort pace · /mi']],
  facts:[['4.2','Miles'],['51:18','Elapsed'],['156','Bpm'],['2.8','Miles left']],
  ask:{word:'Trail',facts:[['7 mi','Loop'],['1,600','Gain · ft'],['82%','Trail']]},
  orb(c,{x,y,r,t}){
    circle(c,x,y,r,'#594323');
    for(let i=0;i<72;i++){
      c.beginPath();
      for(let j=-r;j<r;j+=3)c.lineTo(x-r+2*r*i/72+8*Math.sin(i*.31+j*.067+t*.1)+3*Math.sin(j*.23+i),y+j);
      c.strokeStyle=i%4?'#b0c67499':'#22140a';c.lineWidth=2;c.stroke();
    }
  },
  landscape(c,{w,h,t}){
    const layers=['#9da976','#899962','#526643','#32482b','#14281b'];
    layers.forEach((color,i)=>{
      const g=c.createLinearGradient(0,h*(i*.155+.06),0,h*(i*.155+.38));
      g.addColorStop(0,color);g.addColorStop(1,i===4?color:'#e8e6ce');
      c.beginPath();c.moveTo(0,h);
      for(let x=0;x<=w;x++){
        const k=x+Math.sin(t*.16+i)*9+i*66;
        const ridge=Math.sin(k*.022)+.41*Math.sin(k*.049+i)+.15*Math.sin(k*.123)+.045*Math.cos(k*.46);
        c.lineTo(x,h*(.15+i*.154+.065*ridge));
      }
      c.lineTo(w,h);c.closePath();c.fillStyle=g;c.fill();
    });
  },
  live(c,{w,h,t,palette:p}){
    const cream='#f5f2dd';
    label(c,'North Ridge',21,71,21,p.ink);label(c,'Demo',372,71,16,p.muted,'right');
    label(c,'1,240',15,189,104,p.ink);label(c,'Climb · ft',23,220,18,p.muted);
    circle(c,325,224,39,'#c95520');
    c.save();c.translate(0,226);trail.landscape(c,{w,h:280,t});c.restore();
    c.fillStyle='#14281b';c.fillRect(0,505,w,h-505);
    label(c,'10:42',18,527,69,cream);
    label(c,'Effort pace · /mi',23,556,17,cream);
    label(c,'4.2 mi',371,530,34,cream,'right');label(c,'2.8 mi left',371,556,16,cream,'right');
    label(c,'51:18',21,627,35,cream);label(c,'156',191,627,35,cream);
    label(c,'Elapsed',22,652,16,cream);label(c,'Heart rate · bpm',191,652,16,cream);
    label(c,'Daylight estimate unavailable',21,702,17,'#e8cb9e');
    label(c,trail.cue,21,768,29,cream);label(c,trail.detail,21,796,17,cream);
  }
};
export default trail;
