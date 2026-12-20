#version 300 es
precision highp float;
out vec4 color;
// Metal inputs: viewport pixels, centre in normalized top-left space, radius
// in viewport widths, seconds, response and paper sweep in [0,1], linear RGB.
uniform vec2 resolution,center;
uniform float radius,time,voiceLevel,thinking,understood,paper;
uniform vec3 colour;
float hash(vec3 p){
  p=fract(p*vec3(.1031,.11369,.13787));
  p+=dot(p,p.yzx+19.19);
  return fract((p.x+p.y)*p.z);
}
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
float lightField(vec2 p,float phase){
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
  return t;
}
vec3 pigment(float k){
  vec3 a=vec3(6.,40.,26.)/255.,b=vec3(11.,107.,69.)/255.;
  vec3 c=vec3(63.,174.,106.)/255.,d=vec3(207.,235.,211.)/255.;
  vec3 value=mix(a*.38,b,smoothstep(.02,.51,k));
  value=mix(value,c,smoothstep(.42,.76,k));
  return mix(value,d,smoothstep(.7,1.03,k));
}
vec3 film(vec3 x){
  x=max(vec3(.0),x);
  return pow(1.-exp(-x),vec3(.454545));
}
void main(){
  vec2 uv=gl_FragCoord.xy/resolution;uv.y=1.-uv.y;
  float size=radius+.044*voiceLevel+.012*understood;
  vec2 p=(uv-center)*vec2(1.,resolution.y/resolution.x)/size;
  float r=length(p),r2=dot(p,p);
  float t=time*.22;
  float pulse=.98+.046*sin(t*5.)+.5*voiceLevel+.18*understood;
  float exposure=1.-smoothstep(-.46,.46,r+1.-paper*7.);
  vec3 tint=mix(colour,vec3(.025,.97,.29),understood*.63);
  vec3 bloom=tint*(.23*exp(-r2*.62)+.5*exp(-r2*1.53)+.04*exp(-r2*.24));
  bloom+=tint*.105*exp(-max(0.,r-1.)*10.);
  bloom*=1.-smoothstep(1.75,3.05,r);
  float glow=lightField(.75*p/max(1.,r),t);
  bloom*=.68+.52*smoothstep(.28,.97,glow);
  vec3 ambient=mix(film(bloom*pulse),vec3(.969,.953,.957)-vec3(.225,.002,.094)*exp(-r2*.61),exposure);
  vec3 rgb=ambient;
  if(r<1.){
    float z=sqrt(max(0.,1.-r2));
    vec3 N=vec3(p,z),D=refract(vec3(0.,0.,-1.),N,.805);
    float chord=-2.*dot(N,D);
    // Three continuous cloud layers on the refracted chord. The closest
    // veil absorbs light radiated by the two farther sheets.
    vec2 front=(N+D*chord*.083).xy;
    vec2 mid=(N+D*chord*.34).xy;
    vec2 back=(N+D*chord*.65).xy;
    float jitter=hash(vec3(gl_FragCoord.xy,2.))-.5;
    float a=lightField(front*1.043,t+.18*thinking);
    float b=lightField(mid*1.29+vec2(.08,-.045),-.63*t);
    float d=lightField(back*1.54-vec2(.097,-.032),.39*t+.24);
    float fold=clouds(front*5.1+vec2(t*.48,.13*t));
    float mask=smoothstep(-.21,.22,fold+.52*(a-.46));
    float k=.72*a+.21*b+.07*d+.18*fold+.011*jitter;
    vec3 base=pigment(k)*vec3(.79,.96,.94);
    float source=smoothstep(.66,1.05,.64*a+.36*b+.23*fold);
    vec3 radiance=vec3(.83,1.,.77)*(2.6*source*source+.31*mask*smoothstep(.79,1.,d));
    vec3 scattered=pow(base,vec3(2.36))*(.58+.53*mask)+radiance;
    scattered*=vec3(.94,.83,.83)+.29*tint;
    // Tangent paths pick up the internal light in a narrow, variable rim.
    float rim=exp(-97.*(1.-r))*(.56+.32*sin(p.y*4.7-p.x*2.+t));
    vec3 glass=scattered*pulse+vec3(.0004,.005,.002)+tint*.012*pow(r,6.);
    glass+=(tint+vec3(.49,.72,.65))*rim;
    glass+=tint*.39*exp(-16.*(1.-r))*(.5+.5*sin(6.*p.x+3.*p.y+t));
    rgb=mix(ambient,film(glass),smoothstep(0.,1.3/(size*resolution.x),1.-r));
  }
  color=vec4(rgb+(hash(vec3(gl_FragCoord.xy,1.))-.5)*.011,1.);
}
