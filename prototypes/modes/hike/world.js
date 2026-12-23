import {terrain} from '../../reel/terrain.js';
const source=await fetch(new URL('./hike.frag',import.meta.url)).then(r=>r.text());
// Demonstration telemetry. Elevation in feet, travel in metres / second.
const sample={value:'4,820',secondary:'42',speed:1.02,slope:0.12,turn:.08,bpm:131,lat:37.74,lon:-119.59,date:'2026-09-19T14:08Z',heading:104};
export function makeWorld(){
  return terrain(source,sample,'grass',(type,run)=>{
    type(run.value,97,20,436);
    type('ft elevation',21,25,477);
    type(run.secondary,75,369,554,'right');
    type('min to summit',21,369,588,'right');
  });
}
