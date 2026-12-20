import {firs} from './forest.js';
import {sunVector} from '../../reel/solar.js';
// The sample run and camera are illustrative. No access to personal location.
export const sample={mph:24,turn:.122,bpm:144,descent:3740,slope:.17,heading:141,lat:39.19,lon:-120.26,date:'2026-12-19T16:01Z'};
const source=await fetch(new URL('./snow.frag',import.meta.url)).then(r=>r.text());
export function makeWorld(){
  const target=document.createElement('canvas');
  const gl=target.getContext('webgl2',{alpha:false,antialias:false,preserveDrawingBuffer:true});
  if(!gl)throw Error('The powder study requires WebGL2');
  const program=gl.createProgram();
  function compile(type,src){
    const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);
    if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));
    gl.attachShader(program,s);gl.deleteShader(s);
  }
  compile(gl.VERTEX_SHADER,'#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}');
  compile(gl.FRAGMENT_SHADER,source);
  gl.linkProgram(program);
  if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const u=name=>gl.getUniformLocation(program,name);
  let seed=917;
  const rnd=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
  function texture(name,unit,fill,repeat){
    gl.activeTexture(gl.TEXTURE0+unit);gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
    fill();
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
    for(const k of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,k,repeat?gl.REPEAT:gl.CLAMP_TO_EDGE);
    gl.generateMipmap(gl.TEXTURE_2D);gl.uniform1i(u(name),unit);
  }
  texture('grain',0,()=>{
    const bytes=Uint8Array.from({length:512*512*4},()=>Math.floor(256*rnd()));
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,512,512,0,gl.RGBA,gl.UNSIGNED_BYTE,bytes);
  },true);
  texture('pines',1,()=>{
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,true);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,firs(rnd));
  },false);
  const glyphs=document.createElement('canvas');
  glyphs.width=1179;glyphs.height=2556;
  const ink=glyphs.getContext('2d');ink.scale(3,3);
  let previous='';
  function numbers(run){
    const key=run.mph+'|'+run.descent;
    if(key===previous)return;
    previous=key;ink.clearRect(0,0,393,852);
    function type(str,size,x,y,align='left'){
      ink.textAlign=align;ink.font='500 '+size+'px Geist';ink.letterSpacing=-.044*size+'px';
      ink.fillText(str,x,y);
    }
    type(String(run.mph),159,14,623);
    type('mph',25,23,657);
    type(run.descent.toLocaleString('en-US'),72,371,463,'right');
    type('ft vertical',21,371,496,'right');
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,glyphs);
    gl.generateMipmap(gl.TEXTURE_2D);
  }
  texture('digits',2,()=>numbers(sample),false);
  const time=u('time'),resolution=u('resolution'),sun=u('sun'),track=u('track'),budget=u('low');
  let slow=0;
  function render(t,run=sample,scale=1){
    numbers(run);
    const width=Math.round(393*scale),height=Math.round(852*scale);
    if(target.width!==width||target.height!==height){
      target.width=width;target.height=height;
      gl.viewport(0,0,width,height);gl.uniform2f(resolution,width,height);
    }
    gl.uniform3fv(sun,sunVector(run,new Date(run.date),run.heading));
    gl.uniform4f(track,run.mph*.44704,run.slope,run.turn,run.bpm);
    gl.uniform1f(time,t);gl.uniform1i(budget,Number(scale<1));
    gl.drawArrays(gl.TRIANGLES,0,3);return target;
  }
  return {render,gl,frame(c,t){
    const start=performance.now();
    const still=matchMedia('(prefers-reduced-motion: reduce)').matches;
    const scale=still?3:((slow>8||navigator.connection?.saveData) ? .75:1);
    c.drawImage(render(t,sample,scale),0,0,393,852);
    if(!still)slow=Math.min(24,Math.max(0,slow+(performance.now()-start>19?2:-.1)));
  }};
}
