import {circle,label} from '../../reel/engine.js';
// Manually marked hold positions for this demonstration.
const holds=[[45,775],[103,706],[164,632],[122,541],[72,460],[137,373],[101,279],[165,181],[88,96],[137,8]];
const climb={
  id:'climb',name:'Climb',title:'Pitch 1',status:'Demo',cue:'Rest',detail:'Manually marked holds',
  palette:{paper:'#63241d',ink:'#fff2da',muted:'#ffd7b6',accent:'#fec178',now:'#f44426'},
  heroes:[['5.10','Grade'],['38','Height · ft']],
  facts:[['2','Attempts'],['6:18','On wall'],['141','Bpm'],['0:24','Rest']],
  ask:{word:'Send it',facts:[['5.10','Grade'],['68 ft','Wall'],['10','Holds']]},
  orb(c,{x,y,r,t}){
    circle(c,x,y,r,'#cc5a2d');
    for(let i=0;i<1400;i++)circle(c,x+Math.sin(i*9.2)*r,y+Math.sin(i*1.15+t*.05)*r,1,'#ffc89175');
  },
  landscape(c,{h,t}){
    c.save();c.scale(1,h/852);
    for(let i=0;i<150;i++){
      c.beginPath();
      for(let y=0;y<858;y+=4){
        const x=i*1.33+35*Math.sin(y*.012+i*.022)+16*Math.sin(y*.033+i*.048)+4*Math.cos(y*.095+i*.036+t*.15);
        c.lineTo(x,y);
      }
      c.strokeStyle='rgba(255,181,114,'+(.07+.22*Math.cos(i*.053)**6)+')';c.lineWidth=.78;c.stroke();
    }
    for(const [i,[x,y]] of holds.entries()){
      c.shadowColor='#ffb952';c.shadowBlur=i===5?39:12;
      circle(c,x,y,i===5?11:5,i>5?'#eea681':'#fff5c9');
      if(i===5){
        c.beginPath();c.arc(x,y,19+6*Math.sin(t*2),0,Math.PI*2);
        c.strokeStyle='#fff8df';c.lineWidth=1.5;c.stroke();
      }
    }
    c.restore();
  },
  live(c,{t,w,h,palette:p}){
    const g=c.createLinearGradient(0,0,w,0);g.addColorStop(0,'#a44022');g.addColorStop(1,'#481518');
    c.fillStyle=g;c.fillRect(0,0,w,h);
    climb.landscape(c,{w,h,t});
    const right=(v,y,size,color=p.ink)=>label(c,v,371,y,size,color,'right',174);
    right('Pitch 1 · Demo',71,18);right('5.10',187,83);right('Grade',217,18,p.muted);
    right('38 ft',325,64);right('Height',353,18,p.muted);
    right('0:24',462,57);right('Rest',488,18,p.muted);
    for(const [i,[v,k]] of climb.facts.slice(0,3).entries()){
      const y=562+i*57;right(v,y,28);label(c,k,203,y,16,p.muted);
    }
    label(c,'Holds entered by hand',22,805,17,p.ink);
  }
};
export default climb;
