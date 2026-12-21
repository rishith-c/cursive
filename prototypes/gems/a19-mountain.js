// East Peak DEM from the ticket. The tree/rock material samples a licensed
// photo (road.jpg), not satellite imagery. One renderer is shared across views.
const trailLight=(()=>{
 const source=new Image()
 source.src='photos/road.jpg'
 const ready=source.decode()
 const cache=new Map()
 let program,vao,count
 function build(){
  program=gl.createProgram()
  function shader(type,s){
    const part=gl.createShader(type)
    gl.shaderSource(part,'#version 300 es\nprecision highp float;\n'+s);gl.compileShader(part)
    if(!gl.getShaderParameter(part,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(part))
    gl.attachShader(program,part)
  }
  shader(gl.VERTEX_SHADER,`
    layout(location=0) in vec3 v;
    uniform vec4 cam; uniform vec3 tilt;
    out vec3 land;
    void main(){
      land=v;
      float c=cos(cam.x),s=sin(cam.x);
      vec2 p=mat2(c,s,-s,c)*(v.xy-vec2(78.,119.));
      gl_Position=vec4(p.x*cam.y+cam.w,((v.z-666.)*tilt.y-p.y*tilt.x)*cam.z+tilt.z,-p.y*.002-(v.z-666.)*.0006,1.-p.y*.002);
    }`)
  shader(gl.FRAGMENT_SHADER,`
    uniform sampler2D trees;
    uniform float dawn;
    in vec3 land;
    out vec4 color;
    float textureAt(vec2 q){
      return dot(texture(trees,q).rgb,vec3(.24,.68,.08));
    }
    void main(){
      vec2 p=land.xy; float z=land.z;
      float a=textureAt(p*.023);
      float b=textureAt(mat2(.8,.6,-.6,.8)*p*.081);
      float c=textureAt(p*.236);
      float fleck=(a-.4)*.38+(b-.38)*.49+(c-.42)*.52;
      vec3 normal=normalize(cross(dFdx(land*vec3(1.,1.,.10)),dFdy(land*vec3(1.,1.,.10))));
      if(normal.z<0.)normal=-normal;
      float side=dot(normal,normalize(vec3(.69,-.68,.24)));
      float rim=smoothstep(.23,.94,side+fleck*.28)*smoothstep(660.,778.,z+18.*fleck);
      float rock=smoothstep(686.,795.,z+fleck*66.+12.*side);
      vec3 pine=mix(vec3(.06,.145,.16),vec3(.32,.435,.29),clamp(.47+.61*side+fleck*.68,0.,1.));
      vec3 stone=mix(vec3(.24,.30,.356),vec3(.68,.60,.51),clamp(.42+.57*side+fleck*.8,0.,1.));
      vec3 base=mix(pine,stone,rock)*(.94+.54*fleck);
      base=mix(base,vec3(.18,.285,.37),.19);
      base=mix(base,vec3(.98,.61,.32)+fleck*.24,rim*(.48+.25*dawn));
      float contour=abs(fract(z/12.+.5)-.5)/max(fwidth(z/12.),.001);
      base*=1.-.23*(1.-smoothstep(.28,1.25,contour));
      float fog=(1.-smoothstep(574.,675.,z+10.*fleck))*.56;
      float dist=(1.-smoothstep(25.,99.,p.y))*.85;
      base=mix(base,vec3(.76,.82,.84),fog);
      base=mix(base,vec3(.99,.78,.62),dist);
      color=vec4(base,1.);
    }`)
  gl.linkProgram(program)
  if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  vao=gl.createVertexArray();gl.bindVertexArray(vao)
  const verts=[],indices=[]
  const interp=(a,b,c,d,t)=>b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*(b-c)+d-a)))
  const stride=127*3+1
  for(let j=0;j<=255*3;j++)for(let i=0;i<stride;i++){
    const x=Math.floor(i/3),y=Math.floor(j/3)
    const row=v=>interp(grid[axis(x-1,v)],grid[axis(x,v)],grid[axis(x+1,v)],grid[axis(x+2,v)],i/3-x)
    verts.push(i/3,j/3,interp(row(y-1),row(y),row(y+1),row(y+2),j/3-y))
    if(i&&j){const k=j*stride+i;indices.push(k-stride-1,k-stride,k-1,k-1,k-stride,k)}
  }
  count=indices.length
  const buffer=(target,data)=>{gl.bindBuffer(target,gl.createBuffer());gl.bufferData(target,data,gl.STATIC_DRAW)}
  buffer(gl.ARRAY_BUFFER,new Float32Array(verts))
  gl.enableVertexAttribArray(0);gl.vertexAttribPointer(0,3,gl.FLOAT,false,0,0)
  buffer(gl.ELEMENT_ARRAY_BUFFER,new Uint32Array(indices))
  gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,source)
  gl.generateMipmap(gl.TEXTURE_2D)
  for(const q of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,q,gl.MIRRORED_REPEAT)
  gl.enable(gl.DEPTH_TEST)
 }
 function draw(canvas,w,h,cam,tilt,dawn){
  if(!program)build()
  canvas.width=w*3;canvas.height=h*3
  const key=[w,h,...cam,...tilt,dawn].join(',')
  if(cache.has(key)){canvas.getContext('2d').drawImage(cache.get(key),0,0);return}
  stage.width=canvas.width;stage.height=canvas.height
  gl.viewport(0,0,stage.width,stage.height)
  gl.clearColor(0,0,0,0);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT)
  gl.uniform4fv(gl.getUniformLocation(program,'cam'),cam)
  gl.uniform3fv(gl.getUniformLocation(program,'tilt'),tilt)
  gl.uniform1f(gl.getUniformLocation(program,'dawn'),dawn)
  gl.drawElements(gl.TRIANGLES,count,gl.UNSIGNED_INT,0)
  const c=canvas.getContext('2d'),sky=c.createLinearGradient(0,0,0,h*1.9)
  sky.addColorStop(0,'#b1ccdf');sky.addColorStop(.34,'#ffded0');sky.addColorStop(.66,'#ffc88c');sky.addColorStop(1,'#ece2d8')
  c.fillStyle=sky;c.fillRect(0,0,w*3,h*3);c.drawImage(stage,0,0)
  if(cache.size<5){
    const saved=canvas.cloneNode()
    saved.getContext('2d').drawImage(canvas,0,0)
    cache.set(key,saved)
  }
 }
 return {ready,draw}
})()
