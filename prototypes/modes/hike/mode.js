import {makeWorld} from './world.js';
let world,details=false;
import {label,circle,material} from '../../reel/engine.js';
const hike={
  id:'hike',name:'Hike',title:'Sunrise Ridge',status:'Demo',cue:'Summit in 42 min',detail:'1.4 mi to go',
  palette:{paper:'#ffc986',ink:'#281410',muted:'#4b3025',accent:'#e04a0d',now:'#f44426',control:'#fff4e5',symbol:'#281410'},
  heroes:[['4,820','Elevation · ft'],['42 min','To summit']],
  facts:[['2.7','Miles'],['1,140','Gain · ft'],['1:21','Elapsed'],['131','Bpm']],
  ask:{word:'Up',facts:[['4.1','Miles'],['1,640','Gain · ft'],['2:03','To summit']]},
  orb(c,{x,y,r}){
    const g=c.createLinearGradient(0,y-r,0,y+r);
    g.addColorStop(0,'#fffce6');g.addColorStop(.58,'#ffbb57');g.addColorStop(1,'#ff4d0a');
    circle(c,x,y,r,g);
  },
  landscape(c,{w,h,t}){
    for(let j=0;j<90;j++){
      const u=j/89;
      c.beginPath();c.moveTo(-2,h+2);
      for(let x=-2;x<=w+2;x++){
        const d=x-238+u*146;
        const ridge=22+Math.abs(d)*.47+11*Math.sin(.046*x+u*9)+3*Math.cos(x*.13+u*14);
        const y=ridge*(1-u)+u*(h-28)+20*Math.sin(x*.017+u*8+t*.13)*u;
        c.lineTo(x,y);
      }
      c.lineTo(w+2,h+2);c.closePath();
      c.fillStyle='hsl('+(24-14*u)+' 79% '+(73-62*u)+'%)';c.fill();
      c.strokeStyle='rgba(255,232,190,.48)';c.lineWidth=.63;c.stroke();
    }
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
    label(c,paused?'Paused':hike.title,21,607,26,'white');
    label(c,'Demo',370,607,18,'white','right');
    hike.facts.forEach(([v,k],i)=>{
      const x=22+(i%2)*152,y=683+Math.floor(i/2)*85;
      label(c,v,x,y,32,'white');label(c,k,x,y+24,16,'white');
    });
  }
};
export default hike;
