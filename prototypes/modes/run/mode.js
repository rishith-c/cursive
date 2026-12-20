import {strands,circle} from '../../reel/engine.js';
const data=await fetch(new URL('../../reel/run.json',import.meta.url)).then(r=>r.json());
const at=data.liveSample,rows=data.samples;
const pos=at/(rows.length-1);
const elevation=(x,sigma)=>{
  const i=x*(rows.length-1);
  let v=0,n=0;
  for(let k=Math.max(0,Math.floor(i-4*sigma));k<=Math.min(rows.length-1,i+4*sigma);k++){
    const w=Math.exp(-.5*((i-k)/sigma)**2);v+=rows[k][0]*w;n+=w;
  }
  return v/n;
};
const levels=[2.3,8].map(s=>{
  const ref=elevation(pos,s);
  return Array.from({length:400},(_,x)=>elevation((x-2)/393,s)-ref);
});
let cloud;
export default {
  id:'run',name:'Run',palette:{paper:'#f7f3f4',ink:'#110c10',muted:'#615f62',accent:'#0b6b45',now:'#f44426'},
  title:data.route,status:'Finish 8:30 am',
  heroes:[['1.42','Distance · mi'],['9:55','Pace · /mi']],
  facts:[['14:12','Elapsed'],['148','Heart rate · bpm'],['97','Climb · ft'],['1.58','Remaining · mi']],
  cue:'Right in 320 ft',detail:data.turn.road,
  ask:{word:'Run',facts:[['56°F','Clear'],['87%','Recovery'],['12.4','Week · mi']]},
  orb(c,{x,y,r,t}){cloud??=window.createOrb();cloud(c,x,y,r,3,r>30,t*.45)},
  landscape(c,{w,t,palette:p}){
    const x0=pos*w;
    strands(c,{color:p.accent,line:(x,u)=>{
      const h=levels[0][x+2]*(1-u)+levels[1][x+2]*u;
      const y=254-h*(3-1.5*u)+(1-Math.exp(-(((x-x0)/45)**2)))*(u*14+29*Math.sin(.033*x-3.7*u-t)+14*Math.sin(.057*x+5.2*u-t));
      return y<260?y:260+35*Math.tanh((y-260)/35);
    }});
    c.fillStyle=p.now;c.fillRect(x0-1.2,202,2.4,96);
    circle(c,x0,254,6,p.paper);circle(c,x0,254,4.3,p.now);
  }
};
