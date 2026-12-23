#version 300 es
precision highp float;
uniform sampler2D grain,digits,plants;
uniform vec2 resolution;
uniform vec4 track;
uniform vec3 sun;
uniform float time;
uniform bool low;
out vec4 frag;
const vec3 cold=vec3(.43,.61,.93);
const vec3 warm=vec3(1.28,.64,.24);
float travel;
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
  float crest=.091+.27*exp(-abs(p.x-.157)*6.)+.028*sin(p.x*24.);
  crest-=.095*gauss((p.x+.26)/.22);
  float h=max(crest-.85*v,.18-.59*abs(p.y-1.5+.16*sin(7.*p.x)));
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
  float cover=smoothstep(.45,.90,N.y+.33*rock+.15*bands);
  float visibility=1.;
  for(int j=1;j<6;j++){
    float d=.021*float(j*j);
    vec3 test=p+sun*d;
    visibility=min(visibility,smoothstep(-.01,.013,test.y-mountain(test.xz)));
  }
  vec3 light=vec3(.1,.11,.22)+warm*max(.0,dot(N,sun))*visibility*2.43;
  vec3 rockFace=vec3(.033,.045,.067)+light*(.126+.055*bands+.12*rock);
  vec3 terrain=mix(rockFace,light,cover);
  float fog=sat(.015+.21*z+max(.0,-p.y)*2.32);
  return mix(terrain,vec3(.61,.47,.45),fog)+warm*1.28*exp(-8.*length(rd-sun));
}

// Path coordinates use metres. A warped cellular field gives each pebble
// a separate height, roughness, colour and a contact shadow.
float stones(vec2 p,float scale,out vec4 state){
  p*=scale;
  vec2 id=floor(p);
  float height=0.;state=vec4(0.);
  for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
    vec2 cell=id+vec2(x,y);
    vec4 random=rnd(cell);
    vec2 offset=(p-cell-.2-.6*random.xy)*vec2(1.,1.3);
    float h=.4*random.a+.06-length(offset)*(.8+.16*n(p*6.));
    if(h>height){height=h;state=vec4(offset,random.ba);}
  }
  return height;
}
vec3 rockbed(vec2 p,vec3 key,float d){
  vec4 peb,chip;
  float level=stones(p,6.4,peb),sand=stones(p*2.13,9.2,chip);
  vec4 stone=level>.015?peb:chip;
  float fine=n(p*335.),rough=n(p*80.);
  vec3 N=normalize(vec3(stone.x*3.,.41+stone.w*.33,stone.y*3.)+
    .37*vec3(rough,0.,fine));
  vec3 albedo=mix(vec3(.096,.066,.041),vec3(.39,.322,.239),stone.z);
  if(level<=.015&&sand<=.0)albedo=vec3(.171,.102,.053)*(.8+.52*rough);
  albedo*=1.+.47*fine+.46*rough+.26*fb(p*3.);
  float shadow=stones(p+.056*key.xz,6.4,chip);
  float ao=smoothstep(-.25,.01,level-shadow*.88-.03);
  vec3 color=albedo*(vec3(.19,.186,.21)+warm*max(.0,dot(N,key))*ao*3.95);
  return color+vec3(2.3,1.91,1.56)*step(.43,fine)*pow(sat(dot(N,normalize(key+vec3(0,.55,-.48)))),85.);
}
vec3 finishColor(vec3 col){
  col=clamp((col*(2.51*col+.03))/(col*(2.43*col+.59)+.14),0.,1.);
  return pow(col,vec3(.4545))+(rnd(gl_FragCoord.xy).r-.5)*.013;
}

float path(float z){return .75*sin(z*.47)+.41*cos(z*.87)+track.z*z-.41;}
float ridge(vec2 q){
  float x=q.x-path(q.y);
  float h=.59*fb(q*.26)+.071*fb(q*2.);
  return q.y*track.y-.042*q.y+(.19+h)*smoothstep(.39,1.25,abs(x))-1.37*pow(max(abs(x)-.91,0.),1.32)
    +.043*fb(q*3.)+.056*sin(q.y*1.16);
}
vec3 clouds(vec3 rd,vec3 col){
  if(rd.y>.087)return col;
  // Trace the top of the inversion layer. Self-shadowed folds lie
  // below sunlit edges. Retain high terrain above the cloud deck.
  float optical=0.;
  vec3 fog=vec3(.0);
  for(int i=0;i<30;i++){
    float z=19.+.72*float(i*i);
    vec3 p=rd*z;
    vec2 q=p.xz*.058+time*.004;
    float billow=fb(q)+.19*fb(q*4.7);
    float a=smoothstep(-2.1,2.,-5.+billow*5.6-p.y);
    float lit=sat(.54+1.8*(billow-fb(q+sun.xz*.24))+.37*billow);
    vec3 glow=mix(vec3(.27,.202,.22),vec3(1.72,1.07,.63),lit);
    float absorb=a*(1.-optical)*.49;
    fog+=glow*absorb;optical+=absorb;
    if(optical>.994)break;
  }
  return col*(1.-optical)+fog;
}

vec3 grass(vec3 col,vec3 ro,vec3 rd,float distance){
  const float stepSize=.096;
  float start=floor(travel/stepSize);
  float last=min(travel+distance*rd.z,travel+7.);
  for(int i=0;i<26;i++){
    if(low&&i>15)break;
    float row=floor(last/stepSize)-float(i);
    if(row<start)break;
    vec4 seed=rnd(vec2(row,23.));
    float z=(row+.8*seed.x)*stepSize;
    float dz=z-travel;
    if(dz<.23||dz>distance*rd.z)continue;
    vec3 p=ro+rd*(dz/rd.z);
    float side=sign(p.x-path(z));
    float x=path(z)+side*(.58+seed.z*.31);
    vec2 size=vec2(.29,.25)*(.7+.63*seed.w);
    float u=(p.x-x)/size.x;
    if(abs(u)>.62)continue;
    float h=(p.y-ridge(vec2(x,z)))/size.y+.09;
    if(h<0.||h>1.)continue;
    u+=.058*h*h*sin(time*2.1+z*3.+seed.w);
    if(abs(u)>.49)continue;
    vec2 tile=floor(seed.yz*2.);
    vec2 st=.5*(tile+vec2(u+.5,1.-h));
    float lod=max(.0,log2(512.*dz*1.8/(resolution.y*size.y)));
    vec4 leaf=textureLod(plants,st,lod);
    vec3 pigment=leaf.rgb/max(.001,leaf.a);
    vec3 lit=pigment*pigment*(.55+1.32*h)*(.52+seed.w);
    lit*=vec3(1.65,.81,.32);
    lit+=vec3(1.,.88,.62)*pow(sat(pigment.b),5.)*3.;
    lit*=.26+.74*smoothstep(.18,.76,h);
    col=mix(col,lit,leaf.a*smoothstep(.23,.55,dz));
  }
  return col;
}

vec3 typeset(vec3 color,vec2 uv){
  // Keep the lighting on the path. Only compress bright reflections
  // immediately behind the letters, using the glyph texture's mip chain.
  float shade=textureLod(digits,uv,4.2).a;
  float luma=dot(color,vec3(.213,.715,.072));
  float strength=smoothstep(.01,.42,shade);
  color*=mix(1.,min(1.,.078/max(.0001,luma)),strength);
  return mix(color,vec3(.996,.987,.96),texture(digits,uv).a);
}
vec3 cairn(vec3 col,vec2 p){
  float z=mod(2.1-travel,49.);
  if(z>8.||z<.5)return col;
  float scale=2.1/z;
  p=(p-vec2(196.5,318.))/scale+vec2(196.5,318.);
  p.x+=.52*sin(time*2.);
  for(int i=0;i<6;i++){
    float j=float(i);
    vec2 m=vec2(55.+sin(j*2.5)*11.,665.-j*43.+j*j*1.8);
    vec2 q=p-m;q.y+=q.x*.16*sin(j*2.);
    vec2 r=vec2(99.-j*14.,36.-j*3.6);
    vec2 v=q/r;
    float a=pow(abs(v.x),3.24)+pow(abs(v.y),2.55)+fb(p*.048+j)*.27+.067*n(p*.36);
    if(a>1.04)continue;
    vec3 N=normalize(vec3(v.x,-v.y,1.-a)+vec3(.23*fb(p*.12),.24*n(p*.27),.1));
    float light=pow(sat(dot(N,normalize(vec3(-.43,.83,-.22)))),2.);
    float contact=smoothstep(-1.12,-.54,v.y);
    vec3 tone=vec3(.109,.10,.094)*(.84+.25*sin(j*19.)+.49*fb(p*.083)+.16*n(p*1.11));
    vec3 c=tone*(vec3(.48,.434,.394)+warm*light*8.7);
    c*=.38+.62*max(contact,smoothstep(.37,.88,abs(v.x)));
    c+=warm*.39*smoothstep(.77,1.,a)*sat(-v.x-v.y);
    col=mix(col,c,(1.-smoothstep(.949,1.034,a))*(1.-smoothstep(5.,8.,z)));
  }
  return col;
}
void main(){
  vec2 uv=gl_FragCoord.xy/resolution;uv.y=1.-uv.y;
  vec2 q=(uv-.5)*vec2(.46127,-1.)*1.74;
  travel=track.x*time;
  float angle=.224+.009*sin(time*track.w*.034);
  vec3 rd=normalize(vec3(q.x,q.y*cos(angle)-sin(angle),cos(angle)+q.y*sin(angle)));
  vec3 ro=vec3(path(travel)+.024*sin(time*3.),1.67+ridge(vec2(path(travel),travel)),0.);
  float d=1.;
  for(int i=0;i<86;i++){
    vec3 p=ro+rd*d;
    float gap=p.y-ridge(p.xz+vec2(0.,travel));
    if(gap<.005*d||d>76.)break;
    d+=clamp(gap*.58,min(.036*d,.78),.84);
  }
  vec3 hit=ro+rd*d;
  vec2 point=hit.xz+vec2(0.,travel);
  vec3 col;
  if(d>76.||hit.y-ridge(point)>.026*d){
    col=ridges(rd,sky(rd)*vec3(.8,.58,.53));
    col=clouds(rd,col);
  }else{
    col=rockbed(point,sun,d);
    float sides=smoothstep(.52,.86,abs(point.x-path(point.y))+.17*n(point*5.));
    col=mix(col,vec3(.074,.049,.012)*(.73+.75*fb(point*6.)),sides);
    col*=.71+.34*fb(point*.87);
    col=grass(col,ro,rd,d);
    col=mix(col,vec3(.8,.52,.43),1.-exp(-d*.009));
  }
  col+=warm*.009*exp(-.27*d)/(.022+sq(length(rd-sun)));
  col=cairn(col,uv*vec2(393,852));
  frag=vec4(typeset(finishColor(col),uv),1.);
}
