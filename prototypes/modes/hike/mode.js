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
  live(c,{w,h,t}){
    const sky=c.createLinearGradient(0,0,0,445);
    sky.addColorStop(0,'#97cff0');sky.addColorStop(.51,'#ffe2b9');sky.addColorStop(1,'#ff9946');
    c.fillStyle=sky;c.fillRect(0,0,w,h);
    const ink='#271811',cream='#fff4e5';
    label(c,'Sunrise Ridge',22,65,22,ink);label(c,'Demo',371,65,16,ink,'right');
    label(c,'4,820',15,176,105,ink);
    label(c,'Elevation · ft',22,211,19,ink);
    material(c,hike,277,294,82,t);
    c.save();c.translate(0,293);hike.landscape(c,{w,h:276,t});c.restore();
    c.fillStyle='hsl(10 79% 11%)';c.fillRect(0,568,w,h-568);
    label(c,'42 min',20,554,61,cream);label(c,'To summit',22,584,18,cream);
    for(const [i,[v,k]] of hike.facts.entries()){
      const x=[21,101,206,305][i];
      label(c,v,x,662,34,cream);label(c,k,x,690,16,'#ffd1b5');
    }
    label(c,'1.4 mi to the top',21,768,27,cream);label(c,'500 ft left to climb',22,797,18,cream);
  }
};
export default hike;
