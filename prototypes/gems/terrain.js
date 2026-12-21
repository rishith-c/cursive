// Real East Peak heights. One shared GPU depth buffer for all the maps on a review sheet.
const styles={
 Sage:['#506e57','#dbce9e','#fff9ee','#abc9ce','#f8efda'],
 Clay:['#824831','#e29469','#ffe4c8','#e6af91','#fff2de'],
 Snow:['#607888','#c6d6db','#fffefd','#9fbacf','#fdfbf6'],
 Night:['#142630','#486073','#abbdc0','#142438','#5a7281'],
 Blueprint:['#184577','#337bb6','#9ddadf','#20639a','#88b6ce']
}
// A5 ticket only. Keep this out of the legacy selectable skins.
const navyLand=['#1d3856','#849db6','#d5e2ee','#cbdff0','#f7fbff']
const stage=document.createElement('canvas')
const gl=stage.getContext('webgl2',{antialias:true,preserveDrawingBuffer:true})
const grid=new Float32Array([...north,...dem].map(v=>v*.1))
const axis=(x,y)=>Math.max(0,Math.min(127,x))+128*Math.max(0,Math.min(255,y))
function setup(){
 if(!gl)throw Error('Enable WebGL 2 for the mountain model')
 const program=gl.createProgram()
 function compile(type,code){
  const shader=gl.createShader(type)
  gl.shaderSource(shader,'#version 300 es\nprecision highp float;\n'+code);gl.compileShader(shader)
  if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader))
  gl.attachShader(program,shader)
 }
 compile(gl.VERTEX_SHADER,`
 layout(location=0) in vec2 ij;
 uniform highp sampler2D heights;
 uniform vec4 cam;uniform vec3 tilt;
 uniform float sea;
 uniform highp int layer;
 out vec3 world;
 float heightAt(vec2 uv){return texelFetch(heights,ivec2(uv),0).r;}
 void main(){
   float y=heightAt(ij);
   if(layer==1)y=sea;
   world=vec3(ij.x,y,ij.y);
   vec2 u=ij-vec2(78.,119.);
   vec2 p=mat2(cos(cam.x),sin(cam.x),-sin(cam.x),cos(cam.x))*u;
   float z=1.-p.y*.002;
   gl_Position=vec4(p.x*cam.y+cam.w,((y-666.)*tilt.y-p.y*tilt.x)*cam.z+tilt.z,-p.y*.002-(y-666.)*.0006,z);
 }`)
 compile(gl.FRAGMENT_SHADER,`
 in vec3 world;
 out vec4 color;
 uniform vec3 pal[5];
 uniform highp sampler2D heights;
 uniform highp int layer;
 uniform float sun,sea,progress;
 uniform bool navy;
 float H(vec2 p){return texelFetch(heights,ivec2(clamp(p,vec2(0.),vec2(127.,255.))),0).r;}
 float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
 float noise(vec2 p){vec2 a=floor(p),b=smoothstep(0.,1.,fract(p));return mix(mix(hash(a),hash(a+vec2(1,0)),b.x),mix(hash(a+vec2(0,1)),hash(a+1.),b.x),b.y);}
 void main(){
   vec2 p=world.xz;float h=world.y;
   if(layer==1){
     float f=noise(p*.08)*.57+noise(p*.18)*.25+noise(p*.45)*.12+noise(p*1.2)*.06;
     float den=smoothstep(-22.,60.,sea-H(p)+f*26.);
     vec3 cloud=mix(pal[3],pal[4],.06+f*.86);
     vec3 tint=mix(vec3(.40,.49,.74),vec3(1.,.70,.43),(1.-smoothstep(2.8,3.65,sun)));
     tint=mix(tint,vec3(.64,.84,1.),1.-smoothstep(.65,2.45,sun));
     if(navy){color=vec4(cloud,den*(.43+f*.4));return;}
     color=vec4(mix(cloud,tint,.42),den*(.42+f*.46));return;
   }
   vec3 n=normalize(vec3((H(p-vec2(1,0))-H(p+vec2(1,0)))*.085,1.,(H(p-vec2(0,1))-H(p+vec2(0,1)))*.085));
   vec2 dir=vec2(cos(sun),sin(sun));float shade=0.;
   for(int i=2;i<=26;i+=2){float t=float(i);shade=max(shade,smoothstep(0.,t*3.,H(p+dir*t)-h-t*2.5));}
   float light=dot(n,normalize(vec3(dir.x,.8,dir.y)));
   vec3 base=mix(pal[0],pal[1],smoothstep(575.,765.,h));
   base=mix(base,pal[2],smoothstep(727.,786.,h));
   base*=navy ? .83+.21*light-.17*shade : .84+.31*light-.21*shade;
   float edge=abs(fract(h/12.+.5)-.5)/max(.001,fwidth(h/12.));
   base=mix(base,navy?vec3(20.,43.,72.)/255.:pal[2],.31*(1.-smoothstep(.15,.92,edge)));
   base=mix(base,pal[3],.28*(1.-smoothstep(24.,105.,p.y)));
   float t=clamp((p.x-34.)/55.,0.,1.);
   float d=length(p-vec2(34.+55.*t,101.-6.*t+sin(t*18.)*2.4+sin(t*32.)*.8));
   // Scale the line in screen space so it stays legible even on a foreshortened slope.
   float lineDistance=d/max(.001,length(vec2(dFdx(d),dFdy(d))));
   if(navy && t<=progress){
     base=mix(base,vec3(.06,.14,.26),.87*(1.-smoothstep(2.7,4.,lineDistance)));
     // Sample from fog.jpg at (955,471).
     base=mix(base,vec3(255.,143.,77.)/255.,1.-smoothstep(1.55,2.65,lineDistance));
   }else if(t<=progress){base=mix(base,vec3(1.,.968,.88),1.-smoothstep(.72,1.,d));base=mix(base,vec3(.95,.34,.09),1.-smoothstep(.38,.66,d));}
   color=vec4(base,1.);
 }`)
 gl.linkProgram(program)
 if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
 gl.useProgram(program)
 const points=[],indices=[]
 for(let j=0;j<256;j++)for(let i=0;i<128;i++){
   points.push(i,j)
   const k=i+128*j
   if(i<127&&j<255)indices.push(k,k+1,k+128,k+128,k+1,k+129)
 }
 function buffer(type,data){gl.bindBuffer(type,gl.createBuffer());gl.bufferData(type,data,gl.STATIC_DRAW)}
 buffer(gl.ARRAY_BUFFER,new Float32Array(points));gl.enableVertexAttribArray(0);gl.vertexAttribPointer(0,2,gl.FLOAT,false,0,0)
 buffer(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(indices))
 gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
 gl.texImage2D(gl.TEXTURE_2D,0,gl.R32F,128,256,0,gl.RED,gl.FLOAT,grid)
 for(const t of [gl.TEXTURE_MAG_FILTER,gl.TEXTURE_MIN_FILTER])gl.texParameteri(gl.TEXTURE_2D,t,gl.NEAREST)
 gl.enable(gl.DEPTH_TEST);gl.enable(gl.BLEND);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA)
 return name=>gl.getUniformLocation(program,name)
}
let uniform
function drawTerrain(el,phase=1) {
 uniform ||= setup()
 const skin=el.closest('[data-skin]')?.dataset.skin || 'Sage'
 const palette=skin==='Navy'?navyLand:styles[skin], rgb=palette.flatMap(col=>col.slice(1).match(/../g).map(x=>parseInt(x,16)/255))
 const [yaw,zoom,pitch,rise,offset]=Object.entries({
   kit:[-.5,1.2,.92,.018,.08],friendsMap:[-.33,.92,.66,.11,-.05],map:[.08,1.1,.62,.12,-.04],
   live:[-.45,1.36,.53,.123,-.22],relief:[.42,1.08,.32,.165,-.22],
   summary:[-.25,1.16,.63,.13,-.05],film:[.42,1.14,.53,.12,-.08],builder:[.22,1,.46,.115,-.23],
   ticket:[.16,.98,.46,.09,-.08]
 }).find(([id])=>el.closest('.'+id))?.[1]||[.26,1,.53,.125,-.12]
 gl.uniform3f(uniform('tilt'),pitch,rise,offset)
 const hour=+(el.dataset.hour||7.43), sea=+(el.dataset.sea||667)
 const angle=+(el.dataset.angle||yaw)+.6*(phase-1)
 stage.width=el.width;stage.height=el.height
 gl.viewport(0,0,el.width,el.height)
 gl.clearColor(0,0,0,0);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT)
 // Keep the fog translucent without adding the page colour to already opaque land.
 gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,skin==='Navy'?gl.ONE:gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA)
 gl.uniform1i(uniform('navy'),skin==='Navy'?1:0)
 gl.uniform3fv(uniform('pal[0]'),rgb)
 gl.uniform1f(uniform('progress'),phase)
 gl.uniform1f(uniform('sun'),2.9-(hour-7)*.51)
 gl.uniform1f(uniform('sea'),sea)
 const k=(.024+.013*(1-phase))*Number(el.dataset.zoom||zoom)
 gl.uniform4f(uniform('cam'),angle,k,Math.min(.029,k*el.width/el.height),.48*(1-phase))
 for(let i=0;i<2;i++){gl.uniform1i(uniform('layer'),i);gl.drawElements(gl.TRIANGLES,127*255*6,gl.UNSIGNED_SHORT,0)}
 const c=el.getContext('2d'),sky=c.createLinearGradient(0,0,0,el.height)
 sky.addColorStop(0,palette[3]);sky.addColorStop(.8,palette[4]);c.fillStyle=sky;c.fillRect(0,0,el.width,el.height)
 c.drawImage(stage,0,0)
}
function terrain(height=300,faces=false){
 return `<div class="land" style="height:${height}px"><canvas aria-label="Illustrated East Peak route" width="786" height="${height*2}"></canvas>${faces?[0,1,2].map((i)=>btn('friend',face(i),'pin pin'+i,names[i])).join(''):''}</div>`
}
