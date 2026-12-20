// Four procedurally grown firs, premultiplied into a mipmapped atlas.
// Needle clusters sag beneath irregular cushions of wind-loaded snow.
export function firs(random){
  const atlas=document.createElement('canvas');
  atlas.width=2048;atlas.height=1024;
  const c=atlas.getContext('2d');
  for(let tree=0;tree<4;tree++){
    c.save();c.translate(tree*512+256,0);
    c.beginPath();c.rect(-256,0,512,1024);c.clip();
    c.fillStyle='#312c2c';c.beginPath();c.moveTo(-11,1024);c.lineTo(0,8);c.lineTo(11,1024);c.fill();
    for(let i=0;i<129;i++){
      const u=(Math.floor(random()*23)+random()*.43)/23,y=936-u*936;
      const a=i*2.399+random()*.42;
      const reach=(183+random()*56)*(1-u**1.65)**.9;
      const length=reach*Math.cos(a),sag=reach*(.17+random()*.24+.19*Math.sin(a));
      const shade=.55+random()*.3-.18*Math.cos(a);
      const depth=4+reach*.032;
      c.strokeStyle='#2d3637';c.lineWidth=3;c.beginPath();c.moveTo(0,y);
      c.quadraticCurveTo(length*.45,y+sag*.85,length,y+sag-18);c.stroke();
      for(let k=0;k<23;k++){
        const f=k/22,px=length*f,py=y+sag*f*(1.75-.75*f)-18*f*f;
        for(let n=0;n<6;n++){
          const b=random()*2-1,s=depth*(2.7-1.6*f)*(.6+random());
          c.strokeStyle=random()>.48?'#142527':'#304040';
          c.lineWidth=1+random()*2;c.beginPath();c.moveTo(px,py);
          c.lineTo(px+s*b*1.4,py+s*(1.5-Math.abs(b)*.6));c.stroke();
        }
        if(random()<.32)continue;
        const radius=depth*(1.32-f*.76)*(.42+random()*.7);
        const value=Math.min(247,Math.round(243*shade+random()*28));
        c.fillStyle='rgb('+(value*.58)+','+(value*.77)+','+value+')';
        c.beginPath();c.ellipse(px,py-3,radius*1.26,radius*.84,-.2,0,6.29);c.fill();
        c.fillStyle='rgb('+value*.87+','+value*.95+','+Math.min(255,value+8)+')';
        c.beginPath();c.ellipse(px-radius*.18,py-3-radius*.33,radius*1.08,radius*.56,-.2,0,6.29);c.fill();
      }
    }
    c.restore();
  }
  return atlas;
}
