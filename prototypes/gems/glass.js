// Blur a single cover crop at several radii. Blend in linear light, starting
// below the caption. The same frosted image continues behind the safe area.
const linear=Array.from({length:256},(_,i)=>i<11?i/3294.6:((i/255+.055)/1.055)**2.4)
const encode=Uint8ClampedArray.from({length:16385},(_,i)=>255*(i<52?12.92*i/16384:1.055*(i/16384)**(1/2.4)-.055))
const clamp01=x=>Math.max(0,Math.min(1,x))
const ease=x=>clamp01(x)**2*(3-2*clamp01(x))
function glassLayers(image,w,h,position,lift){
 const surface=document.createElement('canvas')
 surface.width=w;surface.height=h
 const ctx=surface.getContext('2d',{willReadFrequently:true})
 const scale=Math.max(w/image.naturalWidth,h/image.naturalHeight)
 const iw=image.naturalWidth*scale,ih=image.naturalHeight*scale
 ctx.drawImage(image,(w-iw)*position,-lift,iw,ih)
 if(lift){
   ctx.save();ctx.translate(0,2*(ih-lift));ctx.scale(1,-1)
   ctx.drawImage(image,(w-iw)*position,-lift,iw,ih)
   ctx.restore()
 }
 // Pad by reflection to keep saturation at the side and bottom edges.
 const pad=document.createElement('canvas')
 pad.width=w+240;pad.height=h+240
 const dc=pad.getContext('2d')
 for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++){
   dc.setTransform(i?-1:1,0,0,j?-1:1,120+(i>0?2*w:0),120+(j>0?2*h:0))
   dc.drawImage(surface,0,0)
 }
 return [0,4,14,44].map(r=>{
   if(r){ctx.filter='blur('+r+'px)';ctx.drawImage(pad,-120,-120)}
   return ctx.getImageData(0,0,w,h).data
 })
}
function installGlass(phone,end,position=.5){
 const hero=phone.querySelector('.hero'),image=hero.querySelector('img')
 const canvas=document.createElement('canvas')
 hero.prepend(canvas)
 canvas.width=393;canvas.height=852
 canvas.dataset.start=end
 const ctx=canvas.getContext('2d')
 const pixels=ctx.createImageData(393,852)
 const data=pixels.data
 const sky=phone.matches('.sky')
 const titleHeight=phone.matches('.results')?108:sky?100:68
 phone.style.setProperty('--edge',end+'px')
 phone.refreshGlass=()=>{}
 phone.ready=image.decode().then(()=>{
   const lift=+phone.dataset.lift||({place:138,sky:102,discover:226,invite:211,results:28,ticket:158})[phone.classList[0]]||100
   const layers=glassLayers(image,393,852,position,lift)
   let darkest=1,brightest=0
   const topEnd=sky||phone.matches('.discover')?90:39
   for(let y=12;y<topEnd;y++)for(let x=24;x<369;x++){
    const j=4*(393*y+x),v=layers[0]
    const lum=.2126*linear[v[j]]+.7152*linear[v[j+1]]+.0722*linear[v[j+2]]
    darkest=Math.min(darkest,lum);brightest=Math.max(brightest,lum)
   }
   const ink=darkest>.245
   phone.classList.toggle('inkStatus',ink)
   function draw(){
    const shift=sky?(state.time-446)/180:0
    for(let y=0;y<852;y++){
     const depth=y-end
     const level=depth<12?0:depth<36?1:2
     const blend=ease((depth-[0,12,36][level])/[12,24,52][level])
     const low=layers[level],high=layers[level+1]
     const tint=ease(depth/104)
     const statusShade=ink||brightest<.17?0:1-ease((y-topEnd)/104)
     const shadow=phone.matches('.discover')?statusShade:Math.max(statusShade,ease((depth+titleHeight+110)/108))
     const footerBoost=ease((y-686)/175)
     const wash=.384+.14*footerBoost
     for(let k=y*1572;k<(y+1)*1572;k+=4){
       const read=i=>linear[low[k+i]]*(1-blend)+linear[high[k+i]]*blend
       let r=read(0),g=read(1),b=read(2)
       if(shift){r*=1-.45*Math.abs(shift);g*=1+.4*shift;b=b*(1+.65*shift)+.04*Math.abs(shift)}
       const Y=.2126*r+.7152*g+.0722*b
       // Preserve the photograph's texture above the caption, compress highlights
       // for white type, then reveal more of the photo's colour through the glass.
       const dark=(1-shadow)+shadow*.152/(.136+Y)
       const gain=dark*(1-tint)+tint*.34
       const sat=1+tint*1.75
       const base=Y*gain*(1-sat)
       const warm=tint*wash
       const hue=tint*.32
       const avg=(r+g+b)/3
       const value=(v,w)=>clamp01(base+v*gain*sat+warm*w+hue*(Math.sqrt(v)-Math.sqrt(avg)))
       r=value(r,1);g=value(g,.978);b=value(b,.926)
       // Limit vertical exposure changes throughout the material, including
       // bright sun and dark trees. Keep the source hue by correcting all channels.
       if(depth>0){
         const j=k-1572
         let prev=0
         for(let s=-2;s<=2;s++){
           const a=Math.max(y*1572-1572,Math.min(y*1572-4,j+s*4))
           prev+=(.2126*linear[data[a]]+.7152*linear[data[a+1]]+.0722*linear[data[a+2]])*.2
         }
         const d=prev-(.2126*r+.7152*g+.0722*b)
         const correction=d-Math.max(-.0055,Math.min(.0055,d))
         r=clamp01(r+correction);g=clamp01(g+correction);b=clamp01(b+correction)
       }
       data[k]=encode[Math.round(r*16384)];data[k+1]=encode[Math.round(g*16384)]
       data[k+2]=encode[Math.round(b*16384)];data[k+3]=255
     }
    }
    ctx.putImageData(pixels,0,0)
   }
   let request
   phone.refreshGlass=()=>{cancelAnimationFrame(request);request=requestAnimationFrame(draw)}
   draw()
 })
}
