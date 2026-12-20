import {makeWorld} from './world.js';
let world,details=false;
import {label,circle} from '../../reel/engine.js';
const snow={
  id:'snow',name:'Snow',title:'Run 4',status:'Demo',cue:'Downhill',detail:'Time on lift excluded',
  palette:{paper:'#f5f5ff',ink:'#241742',muted:'#54496c',accent:'#6435d7',now:'#f44426'},
  heroes:[['24','Speed · mph'],['3,740','Vertical · ft']],
  facts:[['4','Runs'],['38','Top · mph'],['16:14','Lift time'],['42:36','Ski time']],
  ask:{word:'Carve',facts:[['4','Runs'],['3,740','Vertical · ft'],['38','Top mph']]},
  orb(c,{x,y,r,t}){
    const g=c.createRadialGradient(x-r*.4,y-r*.3,0,x,y,r);
    g.addColorStop(0,'#ffffff');g.addColorStop(1,'#7653bc');circle(c,x,y,r,g);
    for(let i=0;i<56;i++)circle(c,x+r*Math.sin(i*3.2),y-r+(i*71+t*22)%(2*r),1.7,'white');
  },
  landscape(c,{w,h,t}){
    c.save();c.scale(1,h/670);
    const curve=y=>234+.16*y+(9+y*.18)*Math.sin(Math.log(1+y/74)*9.4+.12*Math.sin(t));
    for(let k=-50;k<60;k++){
      c.beginPath();c.moveTo(222+k*1.2,0);
      for(let y=1;y<670;y+=3)c.lineTo(225+y*.24+k*(1+y*.019)+.05*y*Math.cos(k*.07+y*.021+t*.1),y);
      c.strokeStyle=k%5===0?'#a59bd960':'#a198d328';c.lineWidth=.7;c.stroke();
    }
    const finish=457+9*Math.sin(t*.75);
    c.beginPath();
    for(let y=0;y<finish;y++)c.lineTo(curve(y),y);
    c.lineCap='round';c.strokeStyle='#ffffff';c.lineWidth=12;c.stroke();
    c.strokeStyle='#6031d3';c.lineWidth=4;c.stroke();
    circle(c,curve(finish),finish,11,'white');circle(c,curve(finish),finish,7,'#6031d3');
    c.restore();
  },
  immersive:true,
  get details(){return details},
  onTap(){details=!details},
  live(c,{t,paused}){
    world??=makeWorld();
    world.frame(c,t);
    if(!details)return;
    c.save();
    const g=c.createLinearGradient(0,300,0,825);
    g.addColorStop(0,'rgba(9,18,30,0)');g.addColorStop(.42,'rgba(9,18,30,.84)');g.addColorStop(1,'#061121');
    c.fillStyle=g;c.fillRect(0,300,393,552);
    label(c,paused?'Paused':'Run 4',22,617,32,'white');label(c,'Demo',370,617,18,'white','right');
    for(const [i,[v,k]] of snow.facts.entries()){
      const x=22+181*(i%2),y=684+Math.floor(i/2)*89;
      label(c,v,x,y,32,'white');label(c,k,x,y+24,15,'white');
    }
    c.restore();
  }
};
export default snow;
