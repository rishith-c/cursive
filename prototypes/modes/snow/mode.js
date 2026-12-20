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
  live(c,{t,w,h,palette:p}){
    const g=c.createLinearGradient(0,40,w,645);
    g.addColorStop(0,'#ffffff');g.addColorStop(.57,'#f3f2ff');g.addColorStop(1,'#c3b6fc');
    c.fillStyle=g;c.fillRect(0,0,w,h);
    c.save();c.translate(0,70);snow.landscape(c,{w,h:626,t});c.restore();
    label(c,'Run 4',20,82,29,p.ink);label(c,'Demo',371,59,16,p.muted,'right');
    label(c,'24',10,249,158,p.ink,'left',192);label(c,'Speed · mph',22,284,19,p.muted);
    label(c,'3,740',19,425,55,p.ink);label(c,'Vertical · ft',22,457,18,p.muted);
    for(const [i,[v,k]] of snow.facts.entries()){
      const x=22+174*(i%2),y=568+Math.floor(i/2)*94;
      label(c,v,x,y,37,p.ink);label(c,k,x,y+27,16,p.muted);
    }
    label(c,snow.cue,22,765,35,p.ink);label(c,snow.detail,22,795,17,p.muted);
  }
};
export default snow;
