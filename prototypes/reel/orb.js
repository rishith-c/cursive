// The pigment and terrain are separate passes. No image samplers or reel pixels.
function createOrb() {
  const target = document.createElement('canvas');
  target.width = target.height = 1024;
  const gl = target.getContext('webgl2', {alpha:false, preserveDrawingBuffer:true});
  if (!gl) throw Error('Cursive needs WebGL 2 to render the terrain.');
  const program = gl.createProgram();
  function shader(type, source) {
    const stage = gl.createShader(type);
    gl.shaderSource(stage, '#version 300 es\n' + source);
    gl.compileShader(stage);
    if (!gl.getShaderParameter(stage, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(stage));
    gl.attachShader(program, stage);
  }
  shader(gl.VERTEX_SHADER, `
    void main() {
      vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
      gl_Position = vec4(p * 2. - 1., 0., 1.);
    }`);
  shader(gl.FRAGMENT_SHADER, `
    precision highp float;
    out vec4 fragColor;
    uniform int palette;
    uniform float phase;
    float hash(vec2 p) {
      vec3 h=fract(vec3(p.xyx)*vec3(.1031,.0984,.1123));
      h+=dot(h,h.yzx+31.21);
      return fract((h.x+h.y)*h.z);
    }
    float noise(vec2 p) {
      vec2 i=floor(p), f=fract(p);
      f=f*f*(3.-2.*f);
      return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
                 mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
    }
    float clouds(vec2 p) {
      float n=0.,w=.55;
      for(int i=0;i<5;++i) {
        n+=w*(noise(p)-.5);
        p=mat2(1.69,1.21,-1.21,1.69)*p+2.1;
        w*=.48;
      }
      return n;
    }
    float beam(vec2 p,vec2 centre,vec2 axis,vec2 spread) {
      vec2 d=p-centre;
      vec2 b=vec2(dot(d,axis),dot(d,vec2(-axis.y,axis.x)))/spread;
      return exp(-dot(b,b));
    }
    vec3 pigment(float t) {
      vec3 a,b,c,d;
      if (palette==0) {
        a=vec3(.004,.018,.108); b=vec3(.026,.142,.385);
        c=vec3(.065,.55,.90); d=vec3(.73,.96,1.);
      } else if (palette==1) {
        a=vec3(.001,.053,.048); b=vec3(.005,.22,.155);
        c=vec3(.07,.72,.416); d=vec3(.81,1.,.63);
      } else if (palette==3) {
        a=vec3(.006,.072,.064); b=vec3(.024,.205,.142);
        c=vec3(.096,.648,.368); d=vec3(.83,1.,.84);
      } else {
        a=vec3(.155,.002,.018); b=vec3(.61,.024,.012);
        c=vec3(1.,.153,.026); d=vec3(1.,.782,.32);
      }
      return mix(mix(mix(a,b,smoothstep(.00,.38,t)),c,smoothstep(.28,.74,t)),d,smoothstep(.66,1.05,t));
    }
    void main() {
      vec2 p=gl_FragCoord.xy/512.-1.;
      p.y=-p.y;
      float r=length(p);
      vec2 q=p*(.86+.14*r*r);
      q+=.19*vec2(sin(phase+1.3*q.y)-sin(1.3*q.y),cos(phase+q.x)-cos(q.x));
      vec2 shift=vec2(clouds(q*2.5+5.),clouds(2.7*q-4.));
      q+=.26*shift;
      float marble=clouds(q*3.9+shift*.8);
      float t=.29+.21*(1.-r)+.45*marble+.14*shift.y;
      t+=.44*beam(q,vec2(.13,-.17),vec2(.24,-.97),vec2(.85,.34));
      t+=.64*beam(q,vec2(-.88,-.21),vec2(.76,-.65),vec2(.59,.25));
      t+=.54*beam(q,vec2(.54,-.81),vec2(.69,.72),vec2(.58,.195));
      t+=.53*beam(q,vec2(.41,.86),vec2(.79,-.61),vec2(.71,.24));
      t-=.19*smoothstep(.50,.98,r)+.13*smoothstep(.46,.89,p.x);
      t+=.16*beam(q,vec2(-.62,-.60),vec2(.78,-.626),vec2(.45,.095));
      t+=.038*(hash(gl_FragCoord.xy)-.5);
      fragColor=vec4(pigment(t),1.);
    }`);
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const color = gl.getUniformLocation(program,'palette');
  const clock = gl.getUniformLocation(program,'phase');
  const surfaces = new Map();
  let dots;
  return (ctx,x,y,r,tint,mesh=false,phase=0) => {
    if (surfaces.get(tint)?.phase!==phase) {
      gl.uniform1i(color,tint);
      gl.uniform1f(clock,phase);
      gl.drawArrays(gl.TRIANGLES,0,3);
      const image=surfaces.get(tint)?.image || document.createElement('canvas');
      if(image.width!==1024)image.width=image.height=1024;
      image.getContext('2d').drawImage(target,0,0);
      surfaces.set(tint,{image,phase});
    }
    ctx.save();
    ctx.translate(x,y);ctx.scale(r,r);
    ctx.beginPath();ctx.arc(0,0,1,0,Math.PI*2);ctx.clip();
    ctx.imageSmoothingQuality='high';
    ctx.drawImage(surfaces.get(tint).image,-1,-1,2,2);
    if(mesh){
      if(!dots){
        dots=document.createElement('canvas');
        dots.width=dots.height=1024;
        const d=dots.getContext('2d');
        d.setTransform(512,0,0,512,512,512);
        terrain(d);
      }
      ctx.rotate(.07*Math.sin(phase));
      ctx.drawImage(dots,-1,-1,2,2);
    }
    ctx.restore();
  };
}

// Project a folded field of fine dots. The changing slope compresses samples
// into luminous creases along the two ridges. Heights are illustrative.
function terrain(ctx) {
  const {sin,cos,exp,hypot}=Math;
  for(let j=-42;j<=42;j++){
    for(let i=-39;i<=39;i++){
      const u=i/32,v=j/34;
      const r=hypot(u,v);
      if(r>1.12)continue;
      const a=Math.atan2(v,u);
      const fold=.084*sin(5*a+.33)+.033*sin(9*a-.28)+.041*cos(3*a);
      const k=.99-.126*r*r+fold*r;
      const ridge=exp(-(((r-.94)/.13)**2));
      const x=u*k+.05*sin(6*v+1.5*u)+.026*cos(9*u-3*v);
      const y=v*k+.064*cos(u*5+v*2)+.04*sin(7*u-1.6*v)
        +ridge*(.086*sin(6*u+v*2.6)+.045*cos(11*u-v*2));
      const alpha=(.34+.5*ridge+.13*cos(u*6+v*2))*Math.min(1,(1.12-r)*7);
      ctx.fillStyle='rgba(243,255,253,'+alpha+')';
      ctx.beginPath();ctx.arc(x,y,.0038+.0011*ridge,0,Math.PI*2);ctx.fill();
    }
  }
}
