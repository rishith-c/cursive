// Thursday evening example. Forecast, distances and drive times are fixtures.
// See docs/media.md for the licensed Marin illustrations and photographer links.
const weekend=[
 {name:'East Peak',pic:'fog',day:'Saturday',time:'7:24\u00a0AM',sky:'Fog below, clear above.',drive:68,miles:13,
  detail:'At 2,572 ft, the summit may be above the fog. Face east for sunrise.'},
 {name:'Muir Beach',pic:'coast',day:'Saturday',time:'4:57\u00a0PM',sky:'A break in the fog at sunset.',drive:42,miles:17,
  detail:'The fog may lift just before sunset. Look west across the water from the beach.'},
 {name:'Battery Spencer',pic:'bridge',day:'Sunday',time:'7:25\u00a0AM',sky:'Clear over the bay at sunrise.',drive:24,miles:8,
  detail:'A clear morning could put the first light on the bridge. Look east across the bay.'}
]
const backWeekend='<button class="round back" aria-label="Back">'+icon('back')+'</button>'
function returnWeekend(a,fallback){
 a.querySelector('.back').onclick=()=>{
   if(!sheetMode&&document.referrer&&new URL(document.referrer).origin===location.origin)history.back()
   else location.href=fallback
 }
}
