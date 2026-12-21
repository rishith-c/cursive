// A17 · 2. Bake once per forecast. The marker and curve use unsmoothed solar time.
const sunPath=(()=>{
const {clamp,lab,rgb}=colour
const mix=(a,b,u)=>a.map((v,j)=>v+(b[j]-v)*u)
const smooth=t=>clamp(t)**2*(3-2*clamp(t))
const colours=hex=>lab(hex.match(/../g).map(c=>parseInt(c,16)/255))
const keys=[-18,-12,-6,0,6,12,20,32]
// Continuous tangents through the elevation samples in OKLab.
function spline(list){
 const points=list.split(' ').map(colours)
 const tangents=points.map((v,i)=>{
   const a=Math.max(0,i-1),b=Math.min(i+1,keys.length-1)
   return v.map((_,k)=>(points[b][k]-points[a][k])/(keys[b]-keys[a]))
 })
 return e=>{
   if(e<=keys[0])return points[0]
   const j=keys.findIndex(x=>x>=e)
   if(j<0)return points.at(-1)
   const i=j-1,h=keys[j]-keys[i],u=(e-keys[i])/h
   return mix(points[i],points[j],smooth(u)).map((v,k)=>v+h*u*(1-u)*((1-u)*tangents[i][k]-u*tangents[j][k]))
 }
}
const sky=spline('081932 152F4D 244A6C 34638A 3C79A3 347EAE 206EA3 145C99')
const ground=spline('1B3251 555C75 D38779 FF914C FFD689 FFF0CF DBEDF5 B7E3F6')
// A wider angular footprint overhead softens the blue shoulders of the day.
// Sample in degrees rather than pixels, preserving the mapping at different latitudes.
function soften(fn,e,step){
 const samples=[-2,-1,0,1,2].map(n=>fn(e+n*step))
 return [0,1,2].map(i=>(samples[0][i]+4*samples[1][i]+6*samples[2][i]+4*samples[3][i]+samples[4][i])/16)
}
function draw(canvas,day){
 const {start,end,weather}=daylight
 const ctx=canvas.getContext('2d'),w=canvas.width,h=canvas.height
 const pixels=ctx.createImageData(w,h)
 let seed=779
 const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
 for(let x=0;x<w;x++){
   const {sun,cover}=weather(start+(end-start)*x/(w-1),day)
   const top=soften(sky,sun,5),bottom=soften(ground,sun,2)
   const cloud=[.39+.44*smooth((sun+15)/24),-.012,-.021]
   for(let y=0;y<h;y++){
     const v=y/(h-1),f=smooth((v-.12)/.89)
     const c=mix(mix(top,bottom,f),cloud,cover*.84)
     const noise=(random()-random())*1.4,k=(y*w+x)*4
     rgb(c).forEach((n,j)=>pixels.data[k+j]=255*n+noise)
     pixels.data[k+3]=255
   }
 }
 ctx.putImageData(pixels,0,0)
}
return {draw,spline}
})()
