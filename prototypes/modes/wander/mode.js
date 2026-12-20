import {label} from '../../reel/engine.js';
let details=false;
const wander={
  onTap(){details=!details},
  id:'wander',name:'Wander',palette:{paper:'#f7f3f4',ink:'#110c10',muted:'#615f62',accent:'#ec4511',now:'#ec4511'},
  heroes:[],facts:[],title:'Wander',status:'',cue:'',detail:'',
  ask:{word:'Wander',facts:[['Clear','Sky'],['56°F','Air'],['4 mph','Wind']]},
  orb(c,{x,y,r,t}){
    const g=c.createRadialGradient(x+Math.sin(t*.17)*r*.47,y+r*.58,0,x,y,1.12*r);
    g.addColorStop(0,'#cc1f0a');g.addColorStop(.45,'#ff6620');g.addColorStop(1,'#ffecd2');
    c.fillStyle=g;c.fillRect(x-r,y-r,r*2,r*2);
  },
  landscape(c,{h,t}){
    c.save();c.scale(1,h/450);
    const g=c.createLinearGradient(0,0,360,440);
    g.addColorStop(0,'#ffbf61');g.addColorStop(.43,'#ff5719');g.addColorStop(1,'#c42913');
    c.lineWidth=3.2;c.lineCap='round';c.strokeStyle=g;
    c.setLineDash([1110+210*(1-Math.exp(-t/7)),1800]);
    c.stroke(new Path2D('M-8 53C119 83 110 223 241 200C392 175 368 -33 264 49C174 119 401 267 291 349C194 421 10 340 79 274C145 212 150 453 337 405'));
    c.restore();
  },
  live(c,{t,palette:p}){
    if(details){
      label(c,'Home',181,169,123,p.ink,'center',311,true);
      label(c,'1.2 mi',23,286,48,p.ink);label(c,'24:00',371,286,48,p.ink,'right');
      label(c,'Walked',24,315,17,p.muted);label(c,'Elapsed',370,315,17,p.muted,'right');
      c.save();c.translate(0,344);wander.landscape(c,{h:276,t});c.restore();
      label(c,'Retrace your walk',22,696,33,p.ink);
      label(c,'About 24 min back',22,733,19,p.muted);
      label(c,'Demo · Out and back',22,789,15,p.muted);
      return;
    }
    label(c,'Drift',185,229,158,p.ink,'center',330,true);
    c.translate(0,268);wander.landscape(c,{h:450,t});
  }
};
export default wander;
