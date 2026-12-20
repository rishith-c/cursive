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
float noise(vec3 p){
  vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
  vec2 u=mix(vec2(hash(i),hash(i+vec3(0,0,1))),vec2(hash(i+vec3(1,0,0)),hash(i+vec3(1,0,1))),f.x);
  vec2 v=mix(vec2(hash(i+vec3(0,1,0)),hash(i+vec3(0,1,1))),vec2(hash(i+vec3(1,1,0)),hash(i+1.)),f.x);
  return mix(mix(u,v,f.y).x,mix(u,v,f.y).y,f.z)-.5;
}
vec3 film(vec3 x){
  x=max(vec3(.0),x);
  return pow(1.-exp(-x),vec3(.454545));
}
// Two independently drifting, warped density sheets inside the refracted ray.
// Use small steps through each chord, with exact front-to-back transmittance.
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
  vec3 ambient=mix(film(bloom*pulse),vec3(.969,.953,.957)-vec3(.122,.01,.054)*exp(-r2*.61),exposure);
  vec3 rgb=ambient;
  if(r<1.){
    float z=sqrt(max(0.,1.-r2));
    vec3 N=vec3(p,z),D=refract(vec3(0.,0.,-1.),N,.805);
    float chord=-2.*dot(N,D);
    vec3 light=vec3(.043*sin(t*1.2),.049*cos(t*.82),-.033);
    vec3 scattered=vec3(0.),transmit=vec3(1.);
    const int steps=42;
    float dt=chord/float(steps);
    float angle=t*(1.+thinking);
    mat2 rotation=mat2(cos(angle),sin(angle),-sin(angle),cos(angle));
    for(int i=0;i<steps;i++){
      vec3 q=N+D*(float(i)+.5)*dt;
      q.xy=rotation*q.xy;
      float d=length(q-light);
      float v=noise(q*2.2+vec3(t*.41,-t*.55,t*.14));
      float w=noise(q.yzx*3.4+vec3(-t*.21,t*.39,-t*.31)+.62*v);
      float f=q.y+.44*sin(q.x*3.7+t+q.z*2.1)+.37*v+.12*w;
      float g=q.x+.39*sin(4.2*q.y-2.6*q.z-t*.7)+.34*w-.53*v;
      float silk=exp(-19.*f*f)*(.21+.79*pow(.5+.5*cos(126.*f+8.*v),5.));
      silk+=exp(-32.*g*g)*(.16+.84*pow(.5+.5*cos(157.*g-5.*w),6.));
      float fold=exp(-6.*abs(f))+.76*exp(-5.*abs(g));
      float core=exp(-21.*d*d);
      float haze=exp(-5.*d*d);
      float density=.26+.81*fold+silk;
      vec3 source=tint*(.023+2.42*haze+2.1*fold+3.8*silk);
      source+=vec3(.38,1.2,.84)*silk*haze+vec3(12.,17.,14.)*core;
      source*=1.-smoothstep(.59,1.01,d);
      scattered+=source*dt*transmit;
      transmit*=exp(-vec3(1.85,.62,.93)*density*dt);
    }
    // Tangent paths pick up the internal light in a narrow, variable rim.
    float rim=exp(-97.*(1.-r))*(.56+.32*sin(p.y*4.7-p.x*2.+t));
    vec3 glass=scattered*pulse+vec3(.001,.068,.038)+tint*.16*pow(r,6.);
    glass+=(tint+vec3(.49,.72,.65))*rim;
    glass+=tint*.39*exp(-16.*(1.-r))*(.5+.5*sin(6.*p.x+3.*p.y+t));
    rgb=mix(ambient,film(glass),smoothstep(0.,1.3/(size*resolution.x),1.-r));
  }
  color=vec4(rgb+(hash(vec3(gl_FragCoord.xy,1.))-.5)*.011,1.);
}
