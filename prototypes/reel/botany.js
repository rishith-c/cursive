// Four silhouettes of each plant, baked once. The shader places them
// at fixed sites along the path. The wind shifts the tips but not the roots.
export function plants(kind,random){
  const canvas=document.createElement('canvas');
  canvas.width=canvas.height=1024;
  const c=canvas.getContext('2d');
  for(let tile=0;tile<4;tile++){
    c.save();
    c.translate((tile%2)*512,Math.floor(tile/2)*512);
    c.beginPath();c.rect(4,4,504,504);c.clip();
    if(kind==='grass'){
      for(let i=0;i<540;i++){
        const root=256+(random()-.5)*232,y=504-34*random();
        const lean=(random()-.5)*270+(root-256)*.39;
        const h=(.33+.67*random())*(451-Math.abs(lean)*1.44);
        const tip=root+lean,mid=root+lean*.19,high=y-h*.88;
        const w=.85+random()*2.8;
        const light=random(),hue=40+random()*34;
        const g=c.createLinearGradient(0,y,0,y-h);
        g.addColorStop(0,'#211709');
        g.addColorStop(.68,'hsl('+hue+' 52% '+(12+light*28)+'%)');
        g.addColorStop(1,'hsl('+hue+' 74% '+(26+light*50)+'%)');
        c.fillStyle=g;
        c.beginPath();c.moveTo(root,y);
        c.quadraticCurveTo(mid-w,high,tip,y-h);
        c.quadraticCurveTo(mid+w,high,root+w,y);c.fill();
        if(random()<.073){
          c.fillStyle='#fffbd6';c.beginPath();c.arc(tip,y-h,1.9,0,Math.PI*2);c.fill();
        }
      }
    }else{
      for(let i=0;i<9;i++){
        const angle=(i%2?-1:1)*(.18+.57*random()+i*.073);
        const spread=214*Math.sin(angle),rise=458*Math.cos(angle)*(.7+.29*random());
        const drop=147*Math.abs(angle);
        const point=t=>[256+spread*t,504-rise*t-drop*t*(1-t)*2.7];
        const green=81+random()*44,light=15+random()*19;
        const count=32+Math.floor(random()*15);
        for(let j=0;j<count;j++){
          const t=.095+.89*j/count;
          const [x,y]=point(t),[u,v]=point(t+.005);
          const w=(20+15*Math.cos(angle))*Math.pow(Math.sin(t*Math.PI),.6);
          c.save();c.translate(x,y);c.rotate(Math.atan2(v-y,u-x));
          for(const side of [-1,1]){
            c.save();c.scale(1,side);c.rotate(-.27-.35*t-.13*random());
            const length=w*(.85+.36*random()),width=2.3+length*.097;
            const lum=light*(.64+.48*t+.21*random())+side*3;
            c.beginPath();c.moveTo(0,0);
            for(let k=1;k<=24;k++){
              const a=k/24,b=width*Math.pow(Math.sin(a*Math.PI),.54);
              c.lineTo(length*.12*a*a+b*(k%2?.7:1),a*length);
            }
            for(let k=23;k>=0;k--){
              const a=k/24,b=width*Math.pow(Math.sin(a*Math.PI),.54);
              c.lineTo(length*.12*a*a-b*(k%2?.68:1),a*length);
            }
            c.fillStyle='hsl('+green+' 54% '+lum+'%)';c.fill();
            c.strokeStyle='rgba(208,231,119,.43)';c.lineWidth=.65;
            c.beginPath();c.moveTo(0,0);c.lineTo(length*.08,length*.89);c.stroke();
            c.restore();
          }
          c.restore();
        }
        c.strokeStyle='hsl(77 41% '+(light+10)+'%)';c.lineWidth=1.55;
        c.beginPath();c.moveTo(...point(0));
        for(let j=1;j<=32;j++)c.lineTo(...point(j/32));
        c.stroke();
      }
    }
    c.restore();
  }
  return canvas;
}
