import {circle,label,strands,material} from '../../reel/engine.js';
// Low-order geocentric elongation, days from J2000. UTC clock only.
// This determines the terminator, not visibility or safe lighting.
function phase(date){
  const d=date/86400000-10957.5,rad=Math.PI/180;
  const delta=(297.8502+12.19074912*d)*rad;
  const M=(357.5291+.98560028*d)*rad,m=(134.9634+13.06499295*d)*rad;
  return delta+rad*(6.289*Math.sin(m)+1.274*Math.sin(2*delta-m)+.658*Math.sin(2*delta)+.214*Math.sin(2*m)-1.915*Math.sin(M));
}
const angle=phase(Date.now()),fraction=Math.round((1-Math.cos(angle))*50)+'%';
let moon;
function texture(){
  const el=document.createElement('canvas');el.width=el.height=512;
  const c=el.getContext('2d'),img=c.createImageData(512,512);
  const hash=(x,y)=>{const z=Math.sin(x*23.87+y*71.63)*9317;return z-Math.floor(z)};
  function noise(x,y){
    const i=Math.floor(x),j=Math.floor(y),u=x-i,v=y-j;
    return (1-v)*((1-u)*hash(i,j)+u*hash(i+1,j))+v*((1-u)*hash(i,j+1)+u*hash(i+1,j+1));
  }
  for(let j=0;j<512;j++)for(let i=0;i<512;i++){
    const x=i/256-1,y=j/256-1,z=Math.sqrt(Math.max(0,1-x*x-y*y));
    const light=x*Math.sin(angle)-z*Math.cos(angle);
    let n=0;
    // Sample projected surface normals on three planes, so the poles have
    // no singularity and the far limb foreshortens naturally.
    for(let k=4;k<=256;k*=2){
      const v=x*x*noise(y*k+11,z*k+31)+y*y*noise(z*k+15,x*k-49)+z*z*noise(x*k+27.4,y*k+41.2);
      n+=(v-.5)/Math.pow(k,.22);
    }
    const level=light<0?16+7*n:Math.min(255,(222+94*n)*Math.pow(light,.18));
    img.data.set([level*.96,level*.98,level+6,255],(512*j+i)*4);
  }
  c.putImageData(img,0,0);return el;
}
const night={
  id:'night',name:'Night',palette:{paper:'#000000',ink:'#f7f3f4',muted:'#b9beca',accent:'#c1cfff',now:'#f44426'},
  heroes:[['1.42','Miles'],['9:55','Pace · /mi']],
  facts:[['14:12','Elapsed'],['148','Heart rate · bpm'],['97','Climb · ft'],['1.58','Miles left']],
  title:'Night',status:fraction+' illuminated',cue:'Right in 320 ft',detail:'JFK Promenade',
  ask:{word:'Night',facts:[[fraction,'Moon'],['56°F','Weather'],['Off','Sharing']]},
  orb(c,{x,y,r}){moon??=texture();c.drawImage(moon,x-r,y-r,2*r,2*r)},
  landscape(c,{w,h,t,palette:p}){
    const cx=186,y=h*.61;
    const beam=c.createRadialGradient(cx,y,0,cx,y,189);
    beam.addColorStop(0,'#cfdeff78');beam.addColorStop(.47,'#25397442');beam.addColorStop(1,'#00000000');
    c.fillStyle=beam;c.fillRect(0,y-189,w,378);
    const silver=c.createLinearGradient(0,0,w,0);
    for(const [x,k] of [[0,'#000000'],[.25,'#283247'],[.472,'#ffffff'],[.62,'#a6c6ff'],[.83,'#23375e'],[1,'#000000']])silver.addColorStop(x,k);
    strands(c,{color:silver,line:(x,u)=>{
      const d=x-cx;
      return y+Math.sin(d*.026)*(41*Math.cos(u*3+t*.34)+30*Math.cos(u*6-d*.013))+.13*d*Math.sin(d*.06);
    }});
    c.shadowBlur=21;c.shadowColor='#d2e8ff';circle(c,cx,y,5,'white');c.shadowBlur=0;
  },
  live(c,{t,w,palette:p}){
    const {ink,muted}=p;
    const aura=c.createRadialGradient(304,105,29,304,105,159);
    aura.addColorStop(0,'#20283c');aura.addColorStop(1,'#000000');
    c.fillStyle=aura;c.fillRect(0,0,w,300);
    material(c,night,304,105,51,t);
    label(c,'Night',21,87,36,ink);
    label(c,fraction+' illuminated',22,116,16,muted);
    night.heroes.forEach(([v,k],i)=>{
      label(c,v,18+i*200,253,81,ink,'left',155);
      label(c,k,22+i*200,286,17,muted);
    });
    c.save();c.translate(0,304);night.landscape(c,{w,h:250,t,palette:p});c.restore();
    night.facts.forEach(([v,k],i)=>{
      const x=22+(i%2)*198,y=586+Math.floor(i/2)*91;
      label(c,v,x,y,41,ink);label(c,k,x,y+27,16,muted);
    });
    label(c,night.cue,22,769,30,ink);label(c,night.detail,22,797,17,muted);
  }
};
export default night;
