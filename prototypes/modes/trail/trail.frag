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
  vec3 color=albedo*(vec3(.35,.39,.61)+warm*max(.0,dot(N,key))*ao*3.2);
  return color+vec3(2.3,1.91,1.56)*step(.43,fine)*pow(sat(dot(N,normalize(key+vec3(0,.55,-.48)))),85.);
}
vec3 finishColor(vec3 col){
  col=clamp((col*(2.51*col+.03))/(col*(2.43*col+.59)+.14),0.,1.);
  return pow(col,vec3(.4545))+(rnd(gl_FragCoord.xy).r-.5)*.013;
}

float path(float z){return .8*sin(z*.31)+.23*sin(z*.56)+track.z*z;}
float soil(vec2 p){
  float side=abs(p.x-path(p.y));
  float rise=smoothstep(.58,2.73,side)*(.56+.81*fb(p*.39));
  return rise+.084*fb(p*1.3)+.16*n(p*.51)+track.y*p.y;
}
vec3 woods(vec3 col,vec3 ro,vec3 rd,float distance){
  for(int i=low?16:26;i>=0;i--){
    float j=float(i),z=1.75+j*1.59-mod(travel+ro.z,1.59);
    if(z>distance*rd.z||z<.32)continue;
    float row=j+floor((travel+ro.z)/1.59);
    vec3 p=ro+rd*z/rd.z;
    vec2 plane=vec2(p.x,p.z+travel);
    float ground=soil(plane);
    float cell=floor(p.x/1.45);
    for(int k=-1;k<=1;k++){
      float slot=cell+float(k);
      vec4 seed=rnd(vec2(slot,row));
      float cx=(slot+.13+.74*seed.x)*1.45;
      if(abs(cx-path(plane.y))<1.07)continue;
      float y=p.y-ground;
      float radius=.121+.394*pow(seed.y,2.);
      float u=p.x-cx+(seed.z-.48)*y*.16+.039*sin(y*1.4+seed.a*41.);
      float mask=radius*(1.+.86*exp(-max(.0,y)*4.))+.014*n(vec2(row,y*9.));
      if(abs(u)>mask||y<-.055)continue;
      float dx=u/mask;
      float angle=asin(dx);
      vec2 q=vec2(angle*radius,y);
      q.x+=.022*fb(q*1.4+slot);
      vec2 grooves=q*vec2(27.,2.31);
      grooves.x+=1.15*fb(grooves*.47);
      float split=fb(grooves);
      float bark=split+.25*fb(grooves*4.);
      float relief=fb(grooves+vec2(.19,.0))-split;
      float crack=1.-smoothstep(-.33,-.13,bark);
      float grainy=n(q*vec2(198,21));
      float side=sqrt(max(.0,1.-dx*dx));
      float rim=pow(1.-side,1.6);
      float moss=smoothstep(.18,.61,fb(q*4.)+.18*grainy+.17-.128*y);
      vec3 wood=vec3(.19,.079,.036)*max(.08,.81+.91*bark+grainy*.52+1.46*relief)*(1.-.83*crack);
      wood=mix(wood,vec3(.12,.21,.019)*(.67+.52*grainy),moss);
      float area=.27+.48*max(.0,dx)+.24*fb(q*1.3);
      wood=wood*area+vec3(.14,.161,.119)*rim*(.55+.48*dx);
      wood*=.33+.67*smoothstep(-.035,.45,y);
      float mist=1.-exp(-sq(z*.034));
      col=mix(wood,vec3(.22,.31,.24),mist);
    }
    // Clumped leaves in separate depth planes. The understory grows
    // beside the wet track. The crowns intercept the low shafts of light.
    float gap=abs(plane.x-path(plane.y));
    float y=p.y-ground;
    float high=smoothstep(3.1,7.6,y);
    float brush=smoothstep(.68,1.26,gap)*(1.-smoothstep(.17,1.26,y));
    if(high+brush>.05){
      vec2 tip=p.xy+vec2(row,0.)+vec2(.018*sin(time*1.63+row),0.);
      float branch=fb(tip*1.38);
      float leaf=n(tip*vec2(17.,33.)+branch);
      float fine=n(tip*vec2(69.,81.));
      float a=smoothstep(.32,.49,branch+.23*leaf+.14*fine+.142*high+.29*brush);
      vec3 hue=mix(vec3(.011,.027,.008),vec3(.068,.156,.025),sat(.32+leaf+.68*fine));
      hue*=.6+.94*smoothstep(.05,.29,branch);
      col=mix(col,mix(hue,vec3(.20,.31,.23),1.-exp(-sq(z*.031))),a);
    }
  }
  return col;
}

vec3 ferns(vec3 col,vec3 ro,vec3 rd,float distance){
  const float stepSize=.40;
  float start=floor(travel/stepSize);
  float last=min(travel+distance*rd.z,travel+14.);
  for(int i=0;i<30;i++){
    if(low&&i>15)break;
    float row=floor(last/stepSize)-float(i);
    if(row<start)break;
    vec4 seed=rnd(vec2(row,23.));
    float z=(row+.8*seed.x)*stepSize;
    float dz=z-travel;
    if(dz<.23||dz>distance*rd.z)continue;
    vec3 p=ro+rd*(dz/rd.z);
    float side=sign(p.x-path(z));
    float x=path(z)+side*(.75+seed.z*.57);
    vec2 size=vec2(.93,.78)*(.7+.63*seed.w);
    float u=(p.x-x)/size.x;
    if(abs(u)>.62)continue;
    float h=(p.y-soil(vec2(x,z)))/size.y+.09;
    if(h<0.||h>1.)continue;
    u+=.058*h*h*sin(time*2.1+z*3.+seed.w);
    if(abs(u)>.49)continue;
    vec2 tile=floor(seed.yz*2.);
    vec2 st=.5*(tile+vec2(u+.5,1.-h));
    float lod=max(.0,log2(512.*dz*1.8/(resolution.y*size.y)));
    vec4 leaf=textureLod(plants,st,lod);
    vec3 pigment=leaf.rgb/max(.001,leaf.a);
    vec3 lit=pigment*pigment*(.55+1.32*h)*(.52+seed.w);
    lit*=vec3(.67,1.32,.84)*(.42+.93*seed.x);
    lit+=vec3(.07,.095,.019)*pow(h,3.2);
    lit=mix(lit,vec3(.17,.28,.21),1.-exp(-dz*.017));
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
void main(){
  vec2 uv=gl_FragCoord.xy/resolution;uv.y=1.-uv.y;
  travel=track.x*time;
  vec2 q=(uv-.5)*vec2(.46127,-1.)*1.78;
  float pitch=.25+.014*sin(time*4.);
  vec3 rd=normalize(vec3(q.x+.21,q.y*cos(pitch)-sin(pitch),cos(pitch)+q.y*sin(pitch)));
  vec3 ro=vec3(path(travel)+.031*sin(time*5.),1.54+.027*sin(time*track.w*.042)+track.y*travel,0.);
  float d=1.;
  for(int i=0;i<42;i++){
    vec3 p=ro+d*rd;
    float delta=p.y-soil(p.xz+vec2(0,travel));
    if(delta<.002*d||d>48.)break;
    d+=clamp(.75*delta,.021,3.6);
  }
  vec3 p=ro+d*rd;
  vec2 cell=p.xz+vec2(0.,travel);
  float bank=smoothstep(.36,.86,abs(cell.x-path(cell.y)));
  vec3 col=vec3(.56,.68,.64);
  if(d<48.&&p.y-soil(cell)<.006*d){
    float wet=fb(cell*vec2(3.2,1.19));
    float textureDetail=n(cell*160.);
    vec3 mud=rockbed(cell,sun,d)*vec3(.24,.22,.19);
    float root=0.;
    float shadow=0.;
    for(int i=0;i<5;i++){
      float j=float(i);
      float edge=mod(cell.y-1.85-j*.49+3.6,7.2)-3.6+(.42-j*.21)*cell.x+.17*fb(cell*2.1+j);
      float width=.024+.026*sat(.51+fb(cell*1.6+j));
      root=max(root,gauss(edge/width));
      shadow=max(shadow,gauss((edge+width)/(1.38*width)));
    }
    mud*=1.-.83*shadow;
    vec3 wood=vec3(.18,.089,.041)*(.12+.37*root+.15*textureDetail+.27*fb(cell*vec2(8.,62.)));
    mud=mix(mud,wood,smoothstep(.16,.92,root));
    float water=1.-smoothstep(-.26,-.16,wet+.34*root+.067*textureDetail+bank*.53);
    if(water>.0){
      vec3 reflectedRay=reflect(rd,normalize(vec3(.026*n(cell*72.),1.,.019*n(cell*105.))));
      vec3 reflected=woods(vec3(.39,.49,.43),vec3(p.x,p.y,p.z),reflectedRay,24.);
      mud=mix(mud,mix(vec3(.012,.009,.006),reflected,.22+.62*pow(1.-abs(rd.y),3.)),water);
    }
    col=mix(mud,vec3(.048,.098,.012)*(.8+.46*textureDetail),bank);
    col*=.56+1.65*smoothstep(.11,.51,fb(cell*1.1));
    col=mix(col,vec3(.26,.35,.29),1.-exp(-sq(d*.034)));
  }
  col=woods(col,ro,rd,d);
  float glow=length(rd-sun);
  vec2 ray=uv-vec2(.15,.05);
  float scatter=fb(vec2(atan(ray.x,ray.y)*3.7,time*.04));
  float gap=smoothstep(-.17,.44,scatter+.27*fb(uv*4.));
  col+=vec3(1.,.92,.64)*(.49*exp(-6.75*glow)+.118*gap*smoothstep(2.,16.,d));
  col=ferns(col,ro,rd,d);
  col*=1.-.47*dot(uv-.5,uv-.5);
  frag=vec4(typeset(finishColor(col),uv),1.);
}
