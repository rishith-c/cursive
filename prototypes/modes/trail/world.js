import {terrain} from '../../reel/terrain.js';
const source=await fetch(new URL('./trail.frag',import.meta.url)).then(r=>r.text());
// Demonstration telemetry. Elevation in feet, travel in metres / second.
const sample={value:'1,240',secondary:'10:42',speed:2.2,slope:0.06,turn:.08,bpm:156,lat:37.74,lon:-119.59,date:'2026-09-19T15:34Z',heading:118};
export function makeWorld(){
  return terrain(source,sample,'fern',(type,run)=>{
    type(run.value,87,16,372);
    type('ft climbed',23,22,415);
    type(run.secondary,60,371,494,'right');
    type('effort pace · /mi',20,370,523,'right');
  });
}
