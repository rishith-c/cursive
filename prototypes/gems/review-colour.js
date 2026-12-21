// OKLab in D65, sRGB in 0…1. Shared by the card baseline and the sun-path studies.
const colour=(()=>{
 const clamp=x=>Math.min(1,Math.max(0,x))
 const linear=x=>x<=.04045?x/12.92:((x+.055)/1.055)**2.4
 const display=x=>clamp(x<=.0031308?12.92*x:1.055*x**(1/2.4)-.055)
 const luminance=rgb=>{const [r,g,b]=rgb.map(linear);return .2126*r+.7152*g+.0722*b}
 function lab(rgb){
  const [r,g,b]=rgb.map(linear)
  const l=Math.cbrt(.4122214708*r+.5363325363*g+.0514459929*b)
  const m=Math.cbrt(.2119034982*r+.6806995451*g+.1073969566*b)
  const s=Math.cbrt(.0883024619*r+.2817188376*g+.6299787005*b)
  return [.2104542553*l+.793617785*m-.0040720468*s,1.9779984951*l-2.428592205*m+.4505937099*s,.0259040371*l+.7827717662*m-.808675766*s]
 }
 function toLinear([L,a,b]){
  const l=(L+.3963377774*a+.2158037573*b)**3
  const m=(L-.1055613458*a-.0638541728*b)**3
  const s=(L-.0894841775*a-1.291485548*b)**3
  return [4.0767416621*l-3.3077115913*m+.2309699292*s,-1.2684380046*l+2.6097574011*m-.3413193965*s,-.0041960863*l-.7034186147*m+1.707614701*s]
 }
 const rgb=c=>toLinear(c).map(display)
 function lifted([L,a,b]){
  const l=Math.max(L,.75+.245*L**1.4)
  const chroma=Math.hypot(a,b)
  const target=chroma<=.05?chroma:.05+.045*(1-Math.exp(-((chroma-.05)/.045)))
  let k=chroma?target/chroma:1,lo=0,hi=k
  for(let i=0;i<10;i++){
   const v=toLinear([l,a*k,b*k])
   const fits=v.every(x=>x>=0&&x<=1)
   if(fits&&i===0)return v.map(display)
   if(fits)lo=k
   else hi=k
   k=(lo+hi)/2
  }
  return rgb([l,a*lo,b*lo])
 }
 return {lab,rgb,luminance,clamp,lifted}
})()
