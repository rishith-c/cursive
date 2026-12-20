import {label,strands,circle} from '../../reel/engine.js';
// Simulated 3 mi race against an even 10:10/mi target.
const race={
  id:'race',name:'Race',palette:{paper:'#d4230d',ink:'#fff8ef',muted:'#fff2e7',accent:'#ffe879',now:'#110c10'},
  heroes:[['14s','Ahead'],['15:40','To finish']],
  facts:[['1.42','Miles'],['9:55','Pace · /mi'],['14:12','Elapsed'],['148','Heart rate · bpm']],
  title:'Laurel Loop',status:'3 mi',cue:'1.58 mi to go',detail:'Right in 320 ft',
  ask:{word:'Race',facts:[['3 mi','Course'],['30:30','Target'],['10:10','Pace · /mi']]},
  orb(c,{x,y,r,t}){
    const g=c.createRadialGradient(x+r*.33,y+r*.3,r*.03,x,y,r);
    g.addColorStop(0,'#ffea78');g.addColorStop(.42,'#ff4c07');g.addColorStop(1,'#690010');
    c.fillStyle=g;c.fillRect(x-r,y-r,2*r,2*r);
    for(let i=0;i<68;i++){
      c.strokeStyle='rgba(255,217,109,'+(.11+.085*Math.sin(t+i))+')';
      c.beginPath();c.ellipse(x,y+r*.34,r*(.09+i/60),r*.51,t*.53+i*.04,0,6.29);c.stroke();
    }
  },
  landscape(c,{w,h,t}){
    const mid=h*.5;
    for(const [i,color] of ['#fff5c3','#63060b'].entries()){
      const y=mid+(i?32:-32);
      strands(c,{color,count:76,line:(x,u)=>{
        const d=x-w*.5;
        return y+Math.sin(d*.019)*(20+30*Math.sin(u*4+d*.022+t+i)) + .0008*d*d*(i?-1:1);
      }});
      circle(c,w*.5,y,6,color);
    }
    c.fillStyle='#fff5c3';c.fillRect(w*.5-1,mid-31,2,62);
  },
  live(c,{w,h,t,palette:p}){
    const g=c.createRadialGradient(56,406,10,123,400,497);
    g.addColorStop(0,'#ff5024');g.addColorStop(.5,'#e42b0c');g.addColorStop(1,'#a60710');
    c.fillStyle=g;c.fillRect(0,0,w,h);
    label(c,'Laurel Loop',21,71,20,p.ink);label(c,'3 mile race',372,71,18,p.ink,'right');
    label(c,'14s',10,253,216,p.ink,'left',355);
    label(c,'Ahead of your 30:30 target',22,303,23,p.ink);
    c.save();c.translate(0,313);race.landscape(c,{w,h:198,t});c.restore();
    label(c,'You',205,370,16,p.ink);label(c,'Target',190,482,18,'#190104','right');
    label(c,'15:40',18,580,70,p.ink);label(c,'To finish',22,609,17,p.ink);
    label(c,'9:55',373,580,56,p.ink,'right');label(c,'Pace · /mi',372,609,17,p.ink,'right');
    for(const [i,[v,k]] of [['1.42','Miles'],['14:12','Elapsed'],['148','Bpm']].entries()){
      label(c,v,21+130*i,678,35,p.ink);label(c,k,22+130*i,705,16,p.ink);
    }
    label(c,race.cue,21,769,30,p.ink);label(c,race.detail,22,796,17,p.ink);
  }
};
export default race;
