// Bake the frost once per crop. Only a single cached layer is needed at scroll time.
async function frostCard(img,fixture,profile){
 await img.decode()
 const button=img.parentNode
 const w=button.offsetWidth,h=button.offsetHeight
 const [start,length,radius]=profile??(button.closest('.tiles')?[76,80,10]:h===184?[40,72,12]:[145,110,15])
 const pad=4*radius
 const canvas=(width,height)=>{
   const c=document.createElement('canvas')
   c.width=width;c.height=height
   return c.getContext('2d',{willReadFrequently:true})
 }
 const base=canvas(w+2*pad,h+2*pad)
 const [ax,ay]=getComputedStyle(img).objectPosition.split(' ').map(v=>parseFloat(v)/100)
 const zoom=Math.max(w/img.naturalWidth,h/img.naturalHeight)
 const dw=img.naturalWidth*zoom,dh=img.naturalHeight*zoom
 base.imageSmoothingQuality='high'
 if(fixture==='white')base.drawImage(img,1350,200,450,200,pad,pad,w,h)
 else base.drawImage(img,pad+(w-dw)*ax,pad+(h-dh)*ay,dw,dh)
 // Replicate all four crop edges, including the corners, before blurring.
 for(const [x,to] of [[pad,0],[pad+w-1,pad+w]])base.drawImage(base.canvas,x,pad,1,h,to,pad,pad,h)
 for(const [y,to] of [[pad,0],[pad+h-1,pad+h]])base.drawImage(base.canvas,0,y,w+pad*2,1,0,to,w+pad*2,pad)
 function layer(sigma){
   const ctx=canvas(w,h)
   if(sigma)ctx.filter='blur('+sigma+'px)'
   ctx.drawImage(base.canvas,-pad,-pad)
   return ctx.getImageData(0,0,w,h)
 }
 const output=canvas(w,h),source=layer(0),soft=layer(3),frost=layer(radius)
 const ease=x=>colour.clamp(x)**2*(3-2*colour.clamp(x))
 let luma=0,n=0
 for(let y=start;y<h;y++){
   const t=(y-start)/length,a=ease(t/.65),b=ease((t-.16)/.84)
   for(let x=0;x<w;x++){
     const k=4*(w*y+x)
     const rgb=[frost.data[k]/255,frost.data[k+1]/255,frost.data[k+2]/255]
     if(y>=start+length){luma+=colour.luminance(rgb);n++}
     const light=colour.lifted(colour.lab(rgb))
     for(let j=0;j<3;j++){
       const blended=source.data[k+j]*(1-a)+soft.data[k+j]*a
       source.data[k+j]=blended*(1-b)+light[j]*255*b
     }
   }
 }
 output.putImageData(source,0,0)
 button.dataset.luma=(luma/n).toFixed(3)
 img.replaceWith(output.canvas)
}
window.checkReview=()=>{
 for(const b of document.querySelectorAll('.v1 .sample')){
   const canvas=b.querySelector('canvas'),g=canvas.getContext('2d')
   const {width:w,height:h}=canvas
   if(b.querySelector('img'))throw Error('Duplicate photo at clip edge')
   const luma=Number(b.dataset.luma)
   if(fixture==='dark'&&luma>.1||fixture==='white'&&luma<.7)throw Error('Unexpected source luminance '+luma)
   const y=b.querySelector('span').offsetTop
   const d=g.getImageData(0,y,w,h-y).data
   for(let i=0;i<d.length;i+=4){
     const l=colour.luminance([d[i]/255,d[i+1]/255,d[i+2]/255])
     if(l<.32)throw Error('Dark patch in caption or corner')
   }
 }
}
