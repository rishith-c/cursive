#version 300 es
precision highp float;
uniform sampler2D grain,digits;
uniform float time;
uniform vec2 resolution,track;
uniform vec3 sun;
uniform bool low;
out vec4 frag;
float sat(float x){return clamp(x,0.,1.);}
float sq(float x){return x*x;}
float bell(float x){return exp(-x*x);}
vec4 rand(vec2 p){return textureLod(grain,(p+.5)/512.,0.);}
float n(vec2 p){
  vec2 f=fract(p);
  return rand(floor(p)+f*f*(3.-2.*f)).x-.5;
}
const mat2 rot=mat2(1.77,1.04,-1.04,1.77);
float fb(vec2 p){
  float a=n(p);p=rot*p;
  a+=.53*n(p);p=rot*p;
  a+=.31*n(p);p=rot*p;
  return a+.16*n(p);
}
float fissure(vec2 p){
  float bend=fb(p*.021)*27.+n(p*.18)*5.;
  float slab=abs(p.y-285.+.13*p.x+34.*sin(p.x*.013)+bend);
  float flake=abs(p.x-275.+.29*p.y+31.*sin(p.y*.015)+bend);
  float corner=abs(p.x-36.+p.y*.097+bend*.7);
  return min(slab,min(flake*.67,corner*1.3));
}
float lip(vec2 p){
  return p.y-97.+.16*p.x+15.*sin(p.x*.023)+fb(p*.036)*11.;
}
float margin(vec2 p){
  return 464.-p.x-.104*p.y-.52*max(p.y-343.,0.)+35.*fb(p*.011)+3.*n(p*.23);
}
float ledge(vec2 p){
  return p.y-509.-.18*p.x+27.*sin(p.x*.015)+9.*fb(p*.049);
}
float relief(vec2 p){
  float f=fissure(p),l=lip(p);
  float h=fb(p*.0067)*33.+fb(p*.058)*4.6+n(p*.41)*1.24;
  h+=21.*bell((l+9.)/18.)*bell((p.x-171.)/177.);
  h-=12.*bell((l-8.)/6.);
  float stepEdge=ledge(p);
  h+=38.*bell((stepEdge+1.)/28.)*smoothstep(72.,168.,p.x);
  h-=16.*bell((stepEdge-13.)/5.);
  h+=39.*bell((p.x-133.)/115.)*bell((p.y-458.)/119.);
  h-=65.*sq(1.-smoothstep(-17.,86.,margin(p)));
  return h-17.*bell(f/9.)-13.*bell(f/2.1);
}
// Sightline pitched into a glacial valley. The opposite wall catches
// the last grazing light. Blue extinction accumulates across the floor.
vec3 valley(vec2 p){
  float distance=sat((820.-p.y)/510.);
  vec2 q=vec2(p.x,p.y+(.21*p.x));
  float sunlit=fb(q*vec2(.11,.04))+.44*fb(q*.35);
  float forest=fb(p*.049)+.63*fb(p*.21);
  vec3 granite=mix(vec3(.09,.11,.13),vec3(.51,.4,.28),smoothstep(-.16,.43,sunlit));
  float treeLine=653.+80.*fb(q*.019)+.49*(q.x-253.);
  vec3 pine=mix(vec3(.017,.033,.028),vec3(.104,.146,.064),sat(.45+forest));
  vec3 col=mix(granite,pine,smoothstep(-47.,3.,q.y-treeLine+26.*forest));
  float flow=763.+.36*(p.x-275.)+25.*sin(p.x*.024)+4.*fb(p*.06);
  float river=abs(p.y-flow);
  float road=abs(p.y-(flow-26.+13.*cos(p.x*.031)));
  col=mix(col,vec3(.37,.32,.23),.84*bell(road/1.37));
  col=mix(col,vec3(.45,.42,.34),.64*bell(river/11.));
  col=mix(col,vec3(.16,.432,.531)+.18*fb(p*.14),1.-smoothstep(4.,7.,river));
  for(int i=0;i<3;i++){
    vec2 root=floor((q+float(i)*vec2(1.2,2.6))/vec2(4.,6.));
    vec4 a=rand(root);
    vec2 d=fract((q+float(i)*vec2(1.2,2.6))/vec2(4.,6.))-.5-(a.xy-.5)*.5;
    float tree=1.-smoothstep(.0,.14,abs(d.x)+.17*d.y-.103);
    tree*=1.-smoothstep(.23,.4,abs(d.y));
    tree*=smoothstep(-52.,18.,q.y-treeLine+39.*forest)*smoothstep(8.,17.,river)*smoothstep(.8,4.,road);
    col=mix(col,vec3(.016,.044,.032)+a.z*vec3(.04,.05,.008),tree);
  }
  float spur=255.+79.*sin(p.y*.009)+69.*fb(p*.008);
  col=mix(col,granite*.64,smoothstep(-12.,7.,spur-p.x));
  return mix(col,vec3(.54,.709,.934),.085+.81*distance*distance);
}
float minerals(vec2 p,out vec3 color){
  vec2 cell=p*.44;
  float first=4.,second=4.;vec4 seed=vec4(0.);
  for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
    vec2 id=floor(cell)+vec2(i,j);
    vec4 r=rand(id);
    vec2 d=cell-id-r.xy;
    float dd=dot(d,d);
    if(dd<first){second=first;first=dd;seed=r;}else second=min(second,dd);
  }
  float scale=fb(p*.038);
  float quartz=seed.b+.36*scale+.19*n(p*.57);
  color=mix(vec3(.202,.14,.102),vec3(.48,.438,.375),smoothstep(.15,.85,quartz));
  if(quartz<.065)color=vec3(.047,.042,.039);
  color=mix(color,vec3(.23,.21,.185),.38);
  color*=.73+.32*fb(p*.011)+.24*n(p*.69);
  float vein=abs(p.y+65.-p.x*.22-48.*sin(p.x*.023)+p.x*.3+48.*scale);
  color+=.17*bell(vein/14.);
  color*=.67+.39*smoothstep(.0,.11,second-first)+.21*n(p*.95);
  return seed.a;
}
// A signed distance to the centreline of a segment, in device points.
float link(vec2 p,vec2 a,vec2 b){
  vec2 v=b-a;return length(p-a-v*sat(dot(p-a,v)/dot(v,v)));
}
float rect(vec2 q,vec2 b,float r){
  vec2 d=abs(q)-b+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;
}
float combine(float a,float b,float k){
  float h=sat(.5+.5*(b-a)/k);
  return mix(b,a,h)-k*h*(1.-h);
}
float frame(vec2 p){
  float spine=link(p,vec2(-24.,-36.),vec2(-13.,36.));
  float top=abs(length(p-vec2(1.,-36.))-25.);
  if(p.y> -36.)top=min(length(p-vec2(-24.,-36.)),length(p-vec2(26.,-36.)));
  float toe=abs(length(p-vec2(4.,36.))-17.);
  if(p.y<36.)toe=min(length(p-vec2(-13.,36.)),length(p-vec2(21.,36.)));
  return min(min(spine,top),min(toe,min(link(p,vec2(26.,-36.),vec2(24.,-24.)),link(p,vec2(21.,36.),vec2(21.,26.)))));
}
float gate(vec2 p){
  return link(p,vec2(24.,-25.),vec2(21.,29.));
}
vec2 turn(vec2 p,float a){return mat2(cos(a),sin(a),-sin(a),cos(a))*p;}
vec2 hanger(vec2 p){
  float tab=rect(p-vec2(0.,8.),vec2(19.,33.),14.);
  float hole=length(p-vec2(0.,23.))-10.;
  float hex=max(abs(p.x),dot(abs(p),vec2(.5,.8660254)))-9.3;
  return vec2(max(tab,-hole),hex);
}
vec3 chrome(vec3 N,vec3 base,vec2 p,float wear){
  float hair=n(p*vec2(1.2,4.7)),scratch=step(.36,hair)*step(.0,n(p*.32));
  vec3 hue=mix(base,vec3(.76,.71,.62),scratch*wear);
  vec3 ray=reflect(vec3(0,0,-1),N);
  float f=.18+.8*max(0.,dot(N,sun));
  float softbox=bell((ray.y+.42*ray.x+.38)/.12)+.37*bell((ray.x-.57)/.29);
  vec3 env=mix(vec3(.12,.079,.052),vec3(.72,.84,1.),smoothstep(-.2,.4,-ray.y));
  float polish=.72+.23*fb(p*.36);
  float stripe=bell((ray.x+.31*ray.y-.23)/.058);
  float nick=step(.41,n(p*vec2(.12,1.8)))*step(-.13,n(p*.13));
  return (hue*(f+.13*hair)+env*.16)*(.36+.58*abs(ray.y))+
    (1.6*stripe+softbox*polish)*vec3(1.04,.98,.86)+.44*pow(1.-N.z,3.)+nick*.21;
}
float tube(vec2 p,bool latch){return latch?gate(p):frame(p);}
vec3 biner(vec2 p,vec3 color,vec3 alloy){
  bool latch=gate(p)<frame(p);
  float d=tube(p,latch),r=latch?4.5:6.;
  if(d>r)return color;
  vec2 e=vec2(.13,0.);
  vec2 slope=vec2(tube(p+e,latch)-tube(p-e,latch),tube(p+e.yx,latch)-tube(p-e.yx,latch))/.26;
  vec3 N=normalize(vec3(slope*d/r,sqrt(sat(1.-sq(d/r)))));
  vec3 metal=chrome(N,latch?vec3(.41,.44,.49):alloy,p,1.);
  if(latch&&abs(p.y+19.)<1.)metal*=.14;
  float pin=length(p-vec2(21.,28.));
  if(pin<2.4)metal=vec3(pin<1.7?.28:.031);
  return mix(color,metal,smoothstep(0.,.56,r-d));
}
vec3 hardware(vec2 p,vec3 col){
  // Bolt axis, upper carabiner, sewn sling and lower carabiner.
  vec2 bolt=vec2(87.,335.);
  float swing=.038*sin(time*1.7);
  vec2 k=turn(p-bolt,swing+.085);
  vec2 a=turn(k-vec2(0.,78.),-.068);
  vec2 b=turn(k-vec2(4.,316.),3.25);
  vec2 belt=k-vec2(1.,195.);
  float cord=rect(belt,vec2(12.,71.),6.);
  float shadow=min(min(frame(a+vec2(13.,-15.)),gate(a+vec2(13.,-15.))),min(frame(b+vec2(-16.,16.)),gate(b+vec2(-16.,16.))));
  col*=1.-.67*bell(shadow/10.);
  col*=1.-.61*bell(max(0.,rect(belt+vec2(14.,-13.),vec2(12.,72.),6.))/8.);
  vec2 fix=hanger(p-bolt);
  col*=1.-.56*bell(max(0.,hanger(p-bolt+vec2(5.,-6.)).x)/5.);
  if(fix.x<0.){
    float edge=max(0.,1.+fix.x/3.);
    vec3 normal=normalize(vec3((p-bolt)*edge*.06,1.));
    col=chrome(normal,vec3(.235,.242,.24),p,.7)*(.72+.26*fb(p*.5)+.74*bell(fix.x/2.));
    if(length(p-bolt)<13.)col*=.28;
    if(fix.y<0.)col=chrome(normal,vec3(.36,.35,.32),p,.81)*(.65+.6*bell((fix.y+1.)/.7));
  }
  if(length(a)<76.)col=biner(a,col,vec3(.95,.17,.018));
  if(length(b)<76.)col=biner(b,col,vec3(.072,.112,.145));
  if(cord<0.){
    float weave=.78+.14*sin(k.x*5.)*sin(k.y*3.)+.16*n(k*2.);
    float gradient=(.24+.71*smoothstep(-12.,10.,belt.x))*(.82+.21*sin(k.x*1.9)+.22*fb(p*.19));
    vec3 cloth=vec3(.078,.099,.104);
    if(abs(belt.x)<7.)cloth=vec3(.7,.121,.012);
    if(abs(belt.y)>28.&&abs(belt.y)<56.&&abs(belt.x)<8.)
      cloth=mix(cloth,vec3(.89,.74,.54),smoothstep(.05,.72,sin((belt.y+.27*belt.x)*2.8)));
    col=cloth*gradient*weave;
  }
  return col;
}
void main(){
  vec2 panel=gl_FragCoord.xy/resolution;panel.y=1.-panel.y;
  vec2 pixel=panel*vec2(393,852);
  vec2 sway=vec2(3.*sin(.71*time),1.3*sin(time*track.y*.05236));
  vec2 plane=pixel+sway;
  vec2 q=plane;
  // Intersect the angular wall along a slanted view ray. A few hundred
  // points correspond to the near 30 cm of wall in front of the climber.
  vec2 ray=(plane-vec2(135,210))*.00042+vec2(.07,.14);
  float depth=97.;
  for(int j=0;j<33;j++){
    q=plane-ray*depth;
    float gap=depth-relief(q);
    if(gap<.055)break;
    depth-=gap*.52;
  }
  float cliff=margin(q);
  vec3 col;
  if(cliff<0.){
    vec2 v=pixel+sway*.03;
    col=valley(v)*.42;
    col+=.145*(valley(v+vec2(.87,.35))+valley(v-vec2(.87,.35))+valley(v+vec2(.3,-.93))+valley(v-vec2(.3,-.93)));
  }
  else{
    float e=.38,h=relief(q);
    vec2 offset=vec2(e,0.);
    vec3 N=normalize(vec3(h-relief(q+offset),h-relief(q+offset.yx),e));
    vec3 key=normalize(vec3(sun.x,-sun.y,sun.z));
    float shadow=1.;
    for(int i=0;i<12;i++){
      float t=1.2*pow(1.48,float(i));
      float diff=h+t*key.z-relief(q+key.xy*t);
      shadow=min(shadow,sat(.55+diff*2.8/t));
      if(low&&i>6)break;
    }
    vec3 base;
    float fleck=minerals(q+.55*rand(q*1.3).xy,base);
    float dust=fb(q*.043)*.54+.23*n(q*.72);
    float chalk=bell(lip(q)/20.)*bell((q.x-165.)/110.);
    chalk+=bell((q.x-163.+.24*(q.y-93.))/45.)*bell((q.y-99.)/37.);
    for(int j=0;j<4;j++){
      vec2 d=turn(q-vec2(115.+float(j)*21.,95.+float(j)*3.),.21);
      chalk+=.65*bell(d.x/7.)*bell(d.y/33.);
    }
    base=mix(base,vec3(.92,.92,.87),smoothstep(.2,1.0,chalk*.64+dust));
    float lichen=fb(q*.036)+.29*fb(q*.21)+.31*fb(q*.008);
    base=mix(base,vec3(.34,.366,.106)*(.63+.39*n(q*.9)),smoothstep(.48,.72,lichen));
    float stain=bell((q.x-88.+.043*(q.y-335.)+6.*fb(q*.07))/13.)*smoothstep(334.,360.,q.y)*bell((q.y-365.)/84.);
    base=mix(base,vec3(.29,.077,.015),.79*stain);
    base*=.73+.26*fb(q*vec2(.046,.005))+.19*smoothstep(0.,105.,cliff);
    float cavity=.093+.907*smoothstep(.0,13.,fissure(q));
    float direct=max(.0,dot(N,key))*shadow;
    vec3 light=vec3(.29,.34,.41)*(.54+.46*N.z)+vec3(1.54,1.13,.83)*direct;
    float side=smoothstep(0.,65.,cliff);
    col=base*light*cavity*mix(vec3(.27,.36,.45),vec3(1.),side);
    col*=1.-.59*bell((ledge(q)-20.)/16.)*smoothstep(75.,151.,q.x);
    col+=vec3(.24,.192,.121)*bell((ledge(q)+9.)/9.)*smoothstep(110.,171.,q.x)*shadow;
    col+=.47*step(.83,rand(q*.68).a)*chalk*vec3(.81,.88,.94);
    col+=vec3(.99,.93,.81)*pow(sat(dot(N,normalize(key+vec3(0,0,1)))),72.)*step(.74,fleck)*shadow;
    vec2 uv=(plane+vec2(h*.077,h*.12)+dust*.81)/vec2(393,852);
    float ink=texture(digits,uv).a;
    float quiet=bell((q.x-126.)/141.)*bell((q.y-178.)/66.)+bell((q.x-225.)/109.)*bell((q.y-354.)/46.);
    col*=1.-.58*sat(quiet);
    float chip=smoothstep(.84,.995,rand(q*.72).b)*smoothstep(.41,.8,fleck);
    col=mix(col,(.61+.6*direct)*vec3(1.32,1.22,.99),ink*(1.-chip)*(.66+.34*cavity));
    if(plane.x<194.&&plane.y>288.&&plane.y<755.)col=hardware(plane,col);
  }
  col*=.96-.27*dot(panel-.5,panel-.5);
  col=clamp((col*(2.51*col+.03))/(col*(2.43*col+.59)+.14),0.,1.);
  frag=vec4(pow(col,vec3(.4545))+.013*(rand(pixel).x-.5),1.);
}
