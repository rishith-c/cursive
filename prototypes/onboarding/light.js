// One persistent sphere. Use createLight(canvas).set() from the host.
// The Metal port uses the same N, refract, chord and three drifting layers.
// The fragment returns display RGB, so target a non-sRGB unorm surface.
export async function createLight(canvas){
  const gl=canvas.getContext('webgl2',{alpha:false,antialias:false,preserveDrawingBuffer:true});
  if(!gl)throw Error('The light study requires WebGL2');
  const program=gl.createProgram();
  function add(type,source){
    const s=gl.createShader(type);gl.shaderSource(s,source);gl.compileShader(s);
    if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));
    gl.attachShader(program,s);gl.deleteShader(s);
  }
  add(gl.VERTEX_SHADER,'#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}');
  add(gl.FRAGMENT_SHADER,await fetch(new URL('light.frag',import.meta.url)).then(r=>r.text()));
  gl.linkProgram(program);
  if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const u=id=>gl.getUniformLocation(program,id);
  const settings={voiceLevel:0,thinking:0,understood:0,paper:0,colour:[.012,.92,.44],center:[.5,.47],radius:.31};
  const current={...settings};
  let last=0,id;
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  function paint(now){
    const dt=Math.max(0,now-last);last=now;
    const a=reduced.matches?1:1-Math.exp(-dt/120);
    for(const key of ['voiceLevel','thinking','understood','paper','radius'])current[key]+=a*(settings[key]-current[key]);
    current.colour=current.colour.map((v,i)=>v+a*(settings.colour[i]-v));
    gl.viewport(0,0,canvas.width,canvas.height);
    gl.uniform2f(u('resolution'),canvas.width,canvas.height);
    gl.uniform2fv(u('center'),settings.center);
    gl.uniform1f(u('time'),reduced.matches?2.4:now*.001);
    for(const k of ['voiceLevel','thinking','understood'])gl.uniform1f(u(k),current[k]);
    gl.uniform1f(u('radius'),current.radius);
    gl.uniform1f(u('paper'),current.paper);
    gl.uniform3fv(u('colour'),current.colour);
    gl.drawArrays(gl.TRIANGLES,0,3);
  }
  function tick(now){paint(now);if(!reduced.matches)id=requestAnimationFrame(tick)}
  function restart(){cancelAnimationFrame(id);tick(performance.now())}
  reduced.addEventListener('change',restart);restart();
  return {
    set(next){Object.assign(settings,next);if(reduced.matches)paint(performance.now())},
    stop(){cancelAnimationFrame(id);reduced.removeEventListener('change',restart);gl.deleteProgram(program)}
  };
}
