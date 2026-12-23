import {makeWorld} from './world.js';
let world,details=false;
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
  immersive:true,
  get details(){return details},
  onTap(){details=!details},
  live(c,{t,w,h,paused}){
    world??=makeWorld();world.frame(c,t);
    if(!details)return;
    const g=c.createLinearGradient(0,413,0,632);
    g.addColorStop(0,'transparent');g.addColorStop(1,'#11151c');
    c.fillStyle=g;c.fillRect(0,413,w,h-413);
    label(c,paused?'Paused':trail.title,21,607,26,'white');
    label(c,'Demo',370,607,18,'white','right');
    trail.facts.forEach(([v,k],i)=>{
      const x=22+(i%2)*152,y=683+Math.floor(i/2)*85;
      label(c,v,x,y,32,'white');label(c,k,x,y+24,16,'white');
    });
  }
};
export default trail;
