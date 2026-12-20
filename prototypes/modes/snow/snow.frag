#version 300 es
precision highp float;
uniform sampler2D grain,pines,digits;
uniform vec2 resolution;
uniform vec4 track;
uniform vec3 sun;
uniform float time;
uniform bool low;
out vec4 frag;
const vec3 cold=vec3(.43,.61,.93);
const vec3 warm=vec3(1.08,.74,.39);
float travel,footprint;
float sat(float v){return clamp(v,0.,1.);}
float sq(float v){return v*v;}
float gauss(float v){return exp(-v*v);}
vec4 rnd(vec2 p){return textureLod(grain,(p+.5)/512.,0.);}
float n(vec2 p){
  vec2 f=fract(p);
  return rnd(floor(p)+f*f*(3.-2.*f)).x-.5;
}
float fb(vec2 p){
  const mat2 rot=mat2(1.7,1.17,-1.17,1.7);
  float a=n(p);p=rot*p+3.8;
  a+=.51*n(p);p=rot*p;
  a+=.26*n(p);p=rot*p;
  return a+.14*n(p);
}
vec3 sky(vec3 rd){
  float y=max(0.,rd.y),d=length(rd-sun);
  vec3 ray=mix(vec3(.67,.88,1.26),vec3(.025,.115,.36),1.-exp(-7.9*y));
  vec2 p=rd.xz/(.1+y)*vec2(.72,2.)+time*.009;
  float cloud=smoothstep(.12,.55,fb(p*2.)+.24*fb(p*11.));
  ray=mix(ray,vec3(1.12,1.13,1.15),cloud*.58);
  return ray+warm*(.008/(.001+d*d)+12.*exp(-90.*d)+70.*(1.-smoothstep(.013,.017,d)));
}
// March through two alpine cirques in kilometres. Coarse folds carry rock
// buttresses and smaller erosion channels. Surface slope controls deposition.
float mountain(vec2 p){
  float ridge=1.01+.24*sin(p.x*5.)+.076*sin(p.x*17.);
  float v=abs(p.y-ridge);
  float crest=.118+.2*abs(p.x)+.055*sin(p.x*15.-1.);
  float h=max(crest-.85*v,.25-.59*abs(p.y-1.5+.16*sin(7.*p.x)));
  h-=.183*gauss((p.x+.29)/.265);
  vec2 q=mat2(.82,.57,-.57,.82)*p*vec2(7.1,3.7);
  float a=n(q);
  q.x+=a*.68;
  q=mat2(.89,-.46,.46,.89)*q;
  h+=.108*a-.068*abs(n(q*2.21))-.035*abs(n(q*5.3))+.011*n(q*10.8)+.005*fb(q*18.);
  return h;
}
vec3 ridges(vec3 rd,vec3 col){
  if(rd.y>.43)return col;
  vec3 dir=rd/rd.z;
  float z=.26,delta=1.;
  for(int i=0;i<55;i++){
    vec3 p=dir*z;
    delta=p.y-mountain(p.xz);
    if(delta<.0015||z>1.96)break;
    z+=clamp(delta*.46,.002,.063);
  }
  if(z>1.96||delta>.003)return col;
  vec3 p=dir*z;
  float e=.0017;
  float h=mountain(p.xz);
  vec3 N=normalize(vec3(h-mountain(p.xz+vec2(e,0)),e,h-mountain(p.xz+vec2(0,e))));
  float rock=fb(p.xy*vec2(117.,80.)+p.z*20.);
  float bands=sin(p.y*292.+p.x*74.+rock*3.);
  float cover=smoothstep(.42,.84,N.y+.51*rock+.13*bands);
  float visibility=1.;
  for(int j=1;j<6;j++){
    float d=.021*float(j*j);
    vec3 test=p+sun*d;
    visibility=min(visibility,smoothstep(-.01,.013,test.y-mountain(test.xz)));
  }
  vec3 light=vec3(.086,.178,.39)+warm*max(.0,dot(N,sun))*visibility*2.43;
  vec3 rockFace=vec3(.033,.045,.067)+light*(.126+.055*bands+.12*rock);
  vec3 terrain=mix(rockFace,light,cover);
  float fog=sat(.015+.21*z+max(.0,-p.y)*2.32);
  return mix(terrain,vec3(.67,.81,1.04),fog)+warm*1.28*exp(-8.*length(rd-sun));
}
// Relative height in metres above a sloping plane. Large pillows break
// into sastrugi and a thin brittle layer displaced by each cutting edge.
float drift(vec2 p){
  float x=p.x,z=p.y;
  vec2 a=vec2(x+.24*z,z-.27*x);
  float banks=smoothstep(1.65,7.,abs(x))*(.56+.8*n(p*.36));
  float v=.52*n(a*vec2(.36,.23))+.14*n(a*vec2(.84,1.25))+.054*n(a*vec2(2.1,2.9));
  return v+banks+.19*gauss((abs(x)-1.8-.31*sin(z*1.7))/.68)*(.74+.26*cos(z));
}
float lane(float z,float side){
  return side*(.209+.018*z)+.055*z*z-.035*z+.033*sin(time*.9)*z;
}
float tip(float side){return 1.21-.086*side+.027*sin(time*2.7+side);}
float wind(vec2 p){
  vec2 q=vec2(p.x+.37*p.y,p.y-.34*p.x);
  q.y+=.078*n(q*3.);
  return .018*n(q*vec2(2.6,11.))+.006*n(q*vec2(13.,32.))+.0022*n(q*81.);
}
float cut(vec2 xz){
  float side=sign(xz.x),z=xz.y;
  if(z>1.42||abs(xz.x)<.001)return 0.;
  float w=abs(xz.x-lane(z,side)),a=tip(side)-z;
  vec2 seed=vec2(xz.x,z+travel);
  float crumbs=n(seed*46.)+.48*n(seed*120.);
  float rim=w+.017*crumbs;
  return smoothstep(.028,.13,abs(xz.x))*smoothstep(.035,.33,a)*(-.046*(1.-smoothstep(.067,.092,rim))
    +(.033+.037*crumbs)*gauss((rim-.108)/.027)+.017*gauss((rim-.138)/.052));
}
float refHeight;
float surface(vec2 xz){
  vec2 p=xz+vec2(0,travel);
  float base=(drift(p)-refHeight)*smoothstep(.72,2.8,xz.y);
  base+=.037*sin(3.*xz.y+5.5*xz.x+.6*travel)*smoothstep(.8,1.7,xz.y);
  float fine=wind(p)*(1.-smoothstep(3.,12.,xz.y));
  return base+fine+cut(xz)-track.y*xz.y;
}
float ground(vec3 ro,vec3 rd){
  float fall=-rd.y-track.y*rd.z;
  if(fall<-.05)return 180.;
  float d=1.;
  for(int i=0;i<26;i++){
    vec3 p=ro+rd*d;
    float error=p.y-surface(p.xz);
    if(abs(error)<.0009*d||d>130.)break;
    d+=error/max(.15,fall+.23);
  }
  return d;
}
float firShadow(vec3 p){
  float visibility=1.;
  for(int j=0;j<4;j++){
    float z=6.+float(j)*7.4-mod(travel,7.4);
    float d=(z-p.z)/sun.z;
    if(d<=.0||d>31.)continue;
    vec3 q=p+sun*d;
    for(int k=-1;k<=1;k++){
    float id=floor(q.x/4.3)+float(k);
    vec4 a=rnd(vec2(id,float(j)+floor(travel/7.4)+19.));
    float x=(id+.17+.66*a.x)*4.3;
    if(abs(x)<3.75+.038*z)continue;
    float size=(3.3+7.6*a.y)*(.9+.1*sign(x));
    float base=drift(vec2(x,z+travel))-refHeight-z*track.y-.19;
    vec2 uv=vec2(.5+(q.x-x)/(size*.51),1.-(q.y-base)/size);
    if(any(lessThan(uv,vec2(0)))||any(greaterThan(uv,vec2(1))))continue;
    float fade=smoothstep(0.,.18,min(uv.x,1.-uv.x));
    visibility*=1.-fade*textureLod(pines,vec2((uv.x+floor(a.z*4.))*.25,uv.y),3.6+.057*d).a;
    }
  }
  return visibility;
}
float softness(vec3 p){
  float visibility=1.,d=.012;
  for(int i=0;i<10;i++){
    vec3 q=p+sun*d;
    visibility=min(visibility,5.2*(q.y+.002-surface(q.xz))/d);
    d*=1.78;
  }
  return smoothstep(-.27,.92,visibility);
}
vec3 powder(vec3 p,vec3 rd,float dist){
  vec2 q=p.xz+vec2(0,travel);
  float e=max(.002,dist*footprint);
  vec2 dx=vec2(e,0.);
  float h=surface(p.xz);
  vec3 normal=normalize(vec3(h-surface(p.xz+dx),e,h-surface(p.xz+dx.yx)));
  float close=1.-smoothstep(1.8,9.,dist);
  vec4 crystal=rnd(q*516.);
  vec4 flakes=rnd(q*207.);
  vec3 micro=normalize(normal+vec3(crystal.x-.5,0.,crystal.y-.5)*.17*close);
  float shadow=low?1.:softness(vec3(p.x,h,p.z));
  float side=sign(p.x);
  float delta=abs(p.x-lane(p.z,side));
  float groove=(1.-smoothstep(.072,.124,delta))*smoothstep(.05,.36,tip(side)-p.z);
  shadow*=firShadow(p);
  float diffuse=max(.0,dot(micro,sun));
  float occlusion=1.-.37*groove-.23*max(0.,1.-normal.y);
  float shade=.68+.32*smoothstep(-.03,.43,fb(vec2(q.x+.4*q.y,q.y*.17)*.84));
  float f=dot(normal,-rd);
  vec3 light=vec3(.31,.51,.87)*(.37+.23*normal.y+.17*normal.z);
  light+=warm*(.17+diffuse*3.14)*shadow*shade;
  light+=vec3(.16,.19,.24)*pow(1.-sat(f),3.);
  light*=occlusion*(1.+close*(.099*(crystal.b-.5)+.074*(flakes.x-.5)));
  // A specular facet lights only in a narrow cone about the half vector.
  vec3 facet=normalize(micro+vec3(flakes.y-.5,0.,flakes.z-.5)*1.35);
  float glint=pow(max(.0,dot(facet,normalize(sun-rd))),440.)*crystal.a;
  light+=vec3(3.6,3.4,3.2)*glint*close*shadow;
  light+=vec3(.88,.93,1.)*smoothstep(.94,.996,crystal.g)*smoothstep(.65,.87,flakes.a)*shadow*close;
  return mix(light,cold*1.43,1.-exp(-dist*.014));
}
// Intersect the profiled running surface and the upturned, asymmetric shovel.
vec3 ski(vec3 ro,vec3 rd,vec3 col,float s){
  float d=(ro.y-.012)/max(.08,-rd.y-track.y*rd.z);
  float front=tip(s);
  for(int i=0;i<6;i++){
    float z=d*rd.z;
    float curl=smoothstep(front-.3,front+.12,z);
    d=(ro.y-.013-.126*curl*curl)/max(.08,-rd.y-track.y*rd.z);
  }
  vec3 p=ro+rd*d;
  float z=p.z,u=p.x-lane(z,s),a=front-z;
  float w=.056+.017*smoothstep(.42,1.,z);
  float end=1.-sat(a/.109);
  w*=sqrt(sat(1.-end*end));
  if(z<-.35||a<0.||abs(u)>w)return col;
  float edge=w-abs(u),f=smoothstep(.0,.008,edge);
  vec2 q=vec2(u,z);
  float rib=n(q*vec2(670.,8.))+.45*n(q*vec2(1200.,18.));
  float scratch=smoothstep(.39,.495,n(vec2((u+.06*z)*1050.,z*10.)));
  float mark=front-z+.45*u*s;
  vec3 base=mix(vec3(.021,.031,.046),vec3(1.13,.113,.012),smoothstep(.243,.246,mark));
  if(mark>.277&&mark<.293)base=vec3(.034,.041,.055);
  if(mark>.32&&mark<.329)base=vec3(1.05,.86,.65);
  if(abs(u)<.003&&mark>.07&&mark<.16)base=vec3(.96,.33,.044);
  base*=.79+.25*rib+.21*n(q*130.);
  base+=scratch*.14+(.09+.21*rib)*smoothstep(.8,1.24,z);
  base=mix(vec3(.11,.14,.20)+.49*gauss((edge-.002)/.0016),base,f);
  float frost=fb(q*51.)+.3*n(q*541.)+.82*exp(-edge*95.)+.31*(1.-smoothstep(.23,.63,z));
  base=mix(base,cold*(1.08+.4*n(q*310.)),smoothstep(.48,.65,frost));
  return mix(col,base,smoothstep(0.,.0019,edge));
}
vec3 forest(vec3 rd,float depth,vec3 background){
  vec3 col=background;
  for(int i=15;i>=0;i--){
    float j=float(i);
    float span=7.4;
    float z=6.+j*span-mod(travel,span);
    if(z<1.||z>depth*rd.z)continue;
    float key=j+floor(travel/span);
    float x=rd.x*z/rd.z;
    float cell=floor(x/4.3);
    for(int neighbor=-1;neighbor<=1;neighbor++){
    float slot=cell+float(neighbor);
    vec4 a=rnd(vec2(slot,key+19.));
    float cx=(slot+.17+.66*a.x)*4.3;
    if(abs(cx)<3.75+.038*z)continue;
    float size=(3.3+7.6*a.y)*(.9+.1*sign(cx));
    float base=drift(vec2(cx,z+travel))-refHeight-z*track.y-.19;
    vec2 uv=vec2(.5+(x-cx)/(size*.51),1.-(1.46+rd.y*z/rd.z-base)/size);
    if(any(lessThan(uv,vec2(.001)))||any(greaterThan(uv,vec2(.999))))continue;
    vec4 tree=textureLod(pines,vec2((uv.x+floor(a.z*4.))*.25,uv.y),max(1.7,log2(1024.*footprint*z/size)));
    float haze=1.-exp(-.006*z);
    vec3 bark=pow(max(vec3(.0),tree.rgb/max(tree.a,.01)),vec3(2.2));
    bark*=mix(vec3(.47,.6,.84),vec3(1.2,1.13,1.11),1.-uv.x);
    bark=mix(bark,vec3(.55,.7,1.03),haze);
    col=mix(col,bark,tree.a);
    }
  }
  return col;
}
vec3 spray(vec2 uv,vec3 col){
  float amount=sat(track.x/10.);
  vec2 q=vec2(abs(uv.x-.52),uv.y);
  float thrown=gauss((uv.x-.79-.62*(.87-uv.y))/.185)*gauss((uv.y-.82)/.245);
  float plume=.26*smoothstep(.55,.98,q.y)*smoothstep(.09,.4,q.x)+thrown*.93;
  float mist=fb(uv*vec2(8.,7.)+time*vec2(.4,1.3));
  col=mix(col,vec3(2.22,1.95,1.66),amount*plume*sat(.17+.34*mist));
  for(int j=0;j<5;j++){
    float depth=float(j);
    vec2 p=uv*vec2(.461,1.)*(115.-depth*23.)+vec2(0.,j)*8.3;
    p.y+=time*(12.+depth);
    p.x+=.34*p.y*sign(uv.x-.52);
    vec4 a=rnd(floor(p));
    vec2 offset=fract(p)-.5-(a.xy-.5)*.53;
    float d=length(offset*vec2(1.18,.78));
    float rad=.05+a.z*a.z*.155;
    float particle=(1.-smoothstep(rad*.2,rad+.03+.015*depth,d))*step(a.w,plume*.67);
    col=mix(col,vec3(3.18,2.89,2.45),amount*particle*(.98-.11*depth));
  }
  return col;
}
void main(){
  vec2 uv=gl_FragCoord.xy/resolution;uv.y=1.-uv.y;
  footprint=2.04/resolution.y;travel=track.x*time;
  refHeight=drift(vec2(.0,travel));
  vec2 q=(uv-.5)*vec2(.46127,-1.)*2.04;
  float roll=track.z*cos(time*.85)+.047*sin(time*1.21);
  q=mat2(cos(roll),sin(roll),-sin(roll),cos(roll))*q;
  float pitch=.505+.009*sin(5.*time);
  vec3 rd=normalize(vec3(q.x,q.y*cos(pitch)-sin(pitch),cos(pitch)+q.y*sin(pitch)));
  vec3 ro=vec3(0.,1.46+.015*sin(5.*time),0.);
  float d=ground(ro,rd);
  vec3 p=ro+d*rd;
  bool hit=d<125.&&p.y-surface(p.xz)<.025*d;
  vec3 col=hit?powder(p,rd,d):ridges(rd,sky(rd));
  if(rd.y>-.55)col=forest(rd,hit?d:200.,col);
  float smear=smoothstep(.31,.5,abs(uv.x-.5))*smoothstep(.52,.89,uv.y);
  if(!low&&hit&&smear>.01){
    vec3 sum=col;
    for(int k=-1;k<=1;k+=2){
      vec3 pt=p;pt.z+=float(k)*track.x*.0014*smear;
      sum+=powder(pt,rd,d);
    }
    col=mix(col,sum/3.,smear);
  }
  float alpha=texture(digits,uv).a;
  col=mix(col,vec3(.004,.009,.016)*(1.+.43*col.r),alpha);
  if(uv.y>.52){
    col=ski(ro,rd,col,-1.);col=ski(ro,rd,col,1.);
    col=mix(col,spray(uv,col),smoothstep(.54,.74,uv.y));
  }
  col+=warm*(1.-alpha)*(.093*exp(-3.7*length(rd-sun))+1.6*exp(-24.*length(rd-sun)));
  col*=1.-.27*dot(q,q);
  col*=.94+.012*sin(track.w*time*.10472);
  col=clamp((col*(2.51*col+.03))/(col*(2.43*col+.59)+.14),0.,1.);
  frag=vec4(pow(col,vec3(.4545))+(rnd(gl_FragCoord.xy).r-.5)*.014,1.);
}
