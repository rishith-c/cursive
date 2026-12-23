// Offline 60 Hz sweep. Compare every pixel in the common inner disc.
// Total near-white area upper-bounds every connected clipped patch.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path');
async function run(){
  const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
  try{
    const page=await browser.newPage({reducedMotion:'reduce'});
    await page.route('**/*',r=>{
      const file=path.join(__dirname,path.basename(new URL(r.request().url()).pathname));
      return fs.existsSync(file)?r.fulfill({path:file}):r.abort();
    });
    await page.goto('http://localhost/light.html');await page.evaluate(()=>window.ready);
    for(const level of [0,1,'sweep']){
      const result=await page.evaluate(level=>{
        const canvas=document.querySelector('canvas'),gl=canvas.getContext('webgl2');
        const size=144;
        canvas.width=canvas.height=size;gl.viewport(0,0,size,size);
        const u=k=>gl.getUniformLocation(gl.getParameter(gl.CURRENT_PROGRAM),k);
        gl.uniform2f(u('resolution'),size,size);gl.uniform2f(u('center'),.5,.5);gl.uniform1f(u('radius'),.44);
        const time=u('time'),voice=u('voiceLevel'),pixels=new Uint8Array(size*size*4);
        const last=new Float32Array(size*size);
        const radius=Float32Array.from(last,(_,k)=>Math.hypot(k%size+.5-size/2,Math.floor(k/size)+.5-size/2)/size);
        let peakWhite=0,peakChange=0,peakMeanStep=0,prevMean=0;
        for(let i=0;i<=3600;i++){
          const v=level==='sweep'?.5-.5*Math.cos(i*Math.PI/90):level;
          gl.uniform1f(time,i/60);gl.uniform1f(voice,v);
          gl.drawArrays(gl.TRIANGLES,0,3);
          gl.readPixels(0,0,size,size,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
          let white=0,count=0,diff=0,sum=0,n=0;
          for(let k=0;k<last.length;k++){
            if(radius[k]>.44+.044*v)continue;
            count++;
            const j=k*4;
            if(Math.min(pixels[j],pixels[j+1],pixels[j+2])>=250)white++;
            if(radius[k]>.43)continue;
            const l=(pixels[j]+2*pixels[j+1]+pixels[j+2])/1020;
            sum+=l;diff+=Math.abs(l-last[k]);last[k]=l;n++;
          }
          if(i){
            peakChange=Math.max(peakChange,diff/n);
            peakMeanStep=Math.max(peakMeanStep,Math.abs(sum/n-prevMean));
          }
          prevMean=sum/n;peakWhite=Math.max(peakWhite,white/count);
        }
        return {level,peakWhite,peakChange,peakMeanStep,error:gl.getError()};
      },level);
      console.log(result);
      if(result.peakWhite>1/3||result.peakChange>.05||result.peakMeanStep>.03||result.error)throw Error('Inspect clipping or discontinuity');
    }
  }finally{await browser.close()}
}
run().catch(e=>{console.error(e);process.exitCode=1});
