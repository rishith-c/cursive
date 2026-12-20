// Private optical comparison. Run from the repo with the local reel and Latin
// Fontsource WOFF2 files in FONT_DIR (family names in lowercase kebab-case).
const fs = require('node:fs'), path = require('node:path');
const {chromium} = require('playwright');
const dir = process.env.FONT_DIR || '/private/tmp/cursive-f0ad';
const out = '.concepts/v6';
const families = ["Inter","DM Sans","Geist","Manrope","Public Sans","Space Grotesk","Newsreader","Bodoni Moda","Source Serif 4","Libre Caslon Text","STIX Two Text"];
const data = (p,type) => 'data:'+type+';base64,'+fs.readFileSync(p,'base64');

async function compare({fonts,refs}) {
  const loadImage = async src => {
    const img = new Image(); img.src=src; await img.decode(); return img;
  };
  for (const {name,src,italic,fixed} of fonts) {
    const face = new FontFace(name,'url('+src+')',{weight:fixed?'400':'100 900',style:italic?'italic':'normal'});
    document.fonts.add(await face.load());
  }
  const surface=(w,h)=>{
    const canvas=document.createElement('canvas');
    canvas.width=w;canvas.height=h;
    return canvas.getContext('2d',{willReadFrequently:true});
  };
  const scratch=surface(450,240);
  const cases=[
    {word:'Wait',punctuation:'.',crop:[133,98,270,106],right:374},
    {word:'Type it.',punctuation:'',crop:[137,98,266,106],right:373},
    {word:'Go',punctuation:'?',crop:[80,13,410,188],right:343}
  ];
  for (const [i,item] of cases.entries()) {
    item.ref=await loadImage(refs[i]);
    const [x,y,w,h]=item.crop;
    scratch.drawImage(item.ref,-x,-y);
    const pixels=scratch.getImageData(0,0,w,h).data;
    item.mask=new Uint8Array(w*h);
    let left=w,top=h,right=0,bottom=0,count=0;
    for(let j=0;j<w*h;j++){
      const col=j%w,row=Math.floor(j/w);
      if(col+x>=item.right||Math.max(pixels[4*j],pixels[4*j+1],pixels[4*j+2])>110)continue;
      item.mask[j]=1; count++;
      left=Math.min(left,col);top=Math.min(top,row);
      right=Math.max(right,col);bottom=Math.max(bottom,row);
    }
    Object.assign(item,{left,top,width:right-left+1,height:bottom-top+1,count});
  }
  function setFont(c,f,weight,size,tracking){
    c.font=(f.italic?'italic ':'')+weight+' '+size+'px "'+f.name+'"';
    c.letterSpacing=size*tracking+'px';
  }
  // Mask IoU at source resolution. Match the ink height, then search tightly
  // around it. No scaleX, glyph-by-glyph transforms or outline edits.
  function fit(item,f){
    const {word,width,height,left,top,mask,count,crop:[,,w,h]}=item;
    let best={score:0};
    function test(weight,size,tracking,dx,dy){
      if(f.name==='STIX Two Text')weight=Math.max(400,weight);
      setFont(scratch,f,weight,size,tracking);
      const m=scratch.measureText(word);
      const x=left+(width+m.actualBoundingBoxLeft-m.actualBoundingBoxRight)/2+dx;
      const y=top+(height+m.actualBoundingBoxAscent-m.actualBoundingBoxDescent)/2+dy;
      scratch.clearRect(0,0,450,240);
      scratch.fillText(word,x+35,y+20);
      const a=scratch.getImageData(0,0,450,240).data;
      let both=0,area=0;
      for(let j=3;j<a.length;j+=4){
        if(a[j]<128)continue;
        area++;
        const p=j>>2,col=p%450-35,row=Math.floor(p/450)-20;
        if(col>=0&&col<w&&row>=0&&row<h)both+=mask[row*w+col];
      }
      const score=both/(area+count-both);
      if(score>best.score)best={score,weight,size,tracking,x,y};
    }
    const weights=f.fixed?[400]:f.italic?[350,400,450,500]:[400,450,500,550,600];
    for(const weight of weights){
      setFont(scratch,f,weight,150,0);
      const m=scratch.measureText(word),base=150*height/(m.actualBoundingBoxAscent+m.actualBoundingBoxDescent);
      for(const scale of [.94,.97,1,1.03,1.06]){
        for(let s=-10;s<=1;s++)test(weight,base*scale,s/100,0,0);
      }
    }
    for(const delta of [1,.5]){
      const b=best;
      for(const dw of f.fixed?[0]:[-25,0,25])
        for(let s=-2;s<=2;s++)for(let k=-2;k<=2;k++)
          test(b.weight+dw*delta,b.size+s*delta,b.tracking+k*.004*delta,0,0);
      const ref=best;
      for(let x=-2;x<=2;x++)for(let y=-2;y<=2;y++)
        test(ref.weight,ref.size,ref.tracking,x*delta,y*delta);
    }
    return best;
  }
  const results=fonts.map(({name,italic,fixed})=>{
    const f={name,italic,fixed};
    const matches=cases.map((item,i)=>(i===2)===italic?fit(item,f):null);
    const used=matches.filter(Boolean);
    return {...f,matches,score:used.reduce((a,m)=>a+m.score,0)/used.length};
  });
  const ranked=italic=>results.filter(f=>f.italic===italic).sort((a,b)=>b.score-a.score);
  const sans=ranked(false),serif=ranked(true);
  const board=surface(1584,1576);
  function fill(color,x,y,w,h){board.fillStyle=color;board.fillRect(x,y,w,h)}
  function text(value,x,y,size,bold=false,color='#110C10'){
    board.font=(bold?'600 ':'400 ')+size+'px Inter';board.fillStyle=color;board.fillText(value,x,y);
  }
  fill('#f7f3f4',0,0,1584,1576);
  text('Cursive   /   Outline study',44,58,35,true);
  text('Overlap',951,54,23,true);
  text('Reel only',1110,54,23,true,'#c24319');
  text('Font only',1276,54,23,true,'#007744');
  const pc=n=>(100*n).toFixed(1)+'%';
  for(const [i,item] of cases.entries()){
    const x=40+i*510;
    const [sx,sy,w,h]=item.crop;
    const scale=Math.min(410/w,168/h);
    const ox=x+(478-w*scale)/2;
    text('Frame '+[55,884,612][i],x+12,108,21,true);
    board.drawImage(item.ref,sx,sy,w,h,ox,120+(174-h*scale)/2,w*scale,h*scale);
    for(const [j,f] of (i===2?serif:sans).entries()){
      const m=f.matches[i],y=318+181*j;
      if(j===0)fill('#e0eee6',x,y,481,177);
      const temp=surface(w,h);
      setFont(temp,f,m.weight,m.size,m.tracking);
      temp.fillText(item.word+item.punctuation,m.x,m.y);
      const img=temp.getImageData(0,0,w,h);
      for(let k=0;k<w*h;k++){
        const a=img.data[4*k+3]>=128,b=item.mask[k];
        const rgb=a&&b?[17,12,16]:a?[3,153,102]:[243,95,48];
        img.data.set([...rgb,a||b?255:0],4*k);
      }
      temp.putImageData(img,0,0);
      const sc=Math.min(392/w,120/h);
      board.drawImage(temp.canvas,x+(478-w*sc)/2,y+7+(120-h*sc)/2,w*sc,h*sc);
      text(f.name+'   '+m.weight,x+16,y+158,21,j===0);
      text(pc(m.score),x+387,y+158,21,true);
    }
  }
  text('Best overall',1078,1300,23,true);
  text(sans[0].name+'   '+pc(sans[0].score),1078,1340,26,true,'#075837');
  text(serif[0].name+'   '+pc(serif[0].score),1078,1380,26,true,'#075837');
  text('Score measures the intersection of ink masks divided by their union. Green rows show the best family across its frames.',48,1461,22);
  text('The illustrated dot and question mark appear as font samples only. Both are excluded from scoring, along with the cursor.',48,1500,22);
  text('Each sample uses its natural proportions. Weight, size, tracking and position were fitted independently.',48,1539,22);
  return {sans,serif,png:board.canvas.toDataURL().split(',')[1]};
}
async function main(){
  fs.mkdirSync(out,{recursive:true});
  const fonts=families.map((name,i)=>{
    const id=name==='Newsreader'?'news':name.toLowerCase().replaceAll(' ','-');
    return {name,italic:i>=6,fixed:i===9,src:data(path.join(dir,id+'.woff2'),'font/woff2')};
  });
  const refs=[55,884,612].map(n=>data('.concepts/reel/frames/'+String(n).padStart(5,'0')+'.jpg','image/jpeg'));
  const browser=await chromium.launch({channel:'chrome',headless:true});
  try{
    const page=await browser.newPage();
    const {png,...ranking}=await page.evaluate(compare,{fonts,refs});
    fs.writeFileSync(out+'/font-scores.json',JSON.stringify(ranking,null,2));
    fs.writeFileSync(out+'/type-overlay.png',Buffer.from(png,'base64'));
    console.log(ranking.sans[0],ranking.serif[0]);
  }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1});
