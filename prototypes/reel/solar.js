// Position of the Sun from https://aa.usno.navy.mil/faq/sun_approx.
// A public demo city, never the device's location. Use the city's calendar day.
export const demoCity={name:'San Francisco',lat:37.7749,lon:-122.4194,zone:'America/Los_Angeles'};
export function sunVector({lat,lon},date,heading){
  const d=(date.getTime()-Date.UTC(2000,0,1,12))/86400000;
  const R=Math.PI/180,phi=lat*R;
  const g=(357.529+.98560028*d)*R,q=(280.459+.98564736*d)*R;
  const L=q+(1.915*Math.sin(g)+.02*Math.sin(2*g))*R,e=(23.439-.00000036*d)*R;
  const dec=Math.asin(Math.sin(e)*Math.sin(L));
  const ra=Math.atan2(Math.cos(e)*Math.sin(L),Math.cos(L));
  const hour=(280.46061837+360.98564736629*d+lon)*R-ra;
  const east=-Math.cos(dec)*Math.sin(hour);
  const north=Math.sin(dec)*Math.cos(phi)-Math.cos(dec)*Math.sin(phi)*Math.cos(hour);
  const up=Math.sin(dec)*Math.sin(phi)+Math.cos(dec)*Math.cos(phi)*Math.cos(hour);
  const a=heading*R;
  return [east*Math.cos(a)-north*Math.sin(a),up,north*Math.cos(a)+east*Math.sin(a)];
}
export function daylight(site=demoCity,date=new Date()){
  const {lat,lon,zone}=site;
  const parts=new Intl.DateTimeFormat('en-US',{timeZone:zone,year:'numeric',month:'numeric',day:'numeric'}).formatToParts(date);
  const value=key=>Number(parts.find(p=>p.type===key).value);
  const zero=Date.UTC(value('year'),value('month')-1,value('day'));
  const R=Math.PI/180,phi=lat*R;
  function event(sign){
    let minutes=720-4*lon;
    for(let i=0;i<4;i++){
      const d=(zero+minutes*60000-Date.UTC(2000,0,1,12))/86400000;
      const g=(357.529+.98560028*d)*R,q=(280.459+.98564736*d)*R;
      const L=q+(1.915*Math.sin(g)+.02*Math.sin(2*g))*R,e=(23.439-.00000036*d)*R;
      const dec=Math.asin(Math.sin(e)*Math.sin(L));
      const ra=Math.atan2(Math.cos(e)*Math.sin(L),Math.cos(L));
      const eq=Math.atan2(Math.sin(q-ra),Math.cos(q-ra))/R;
      const cosH=(Math.sin(-.833*R)-Math.sin(phi)*Math.sin(dec))/(Math.cos(phi)*Math.cos(dec));
      if(Math.abs(cosH)>1)return null;
      minutes=720-4*(lon+eq-sign*Math.acos(cosH)/R);
    }
    const stamp=new Date(zero+Math.round(minutes)*60000);
    return stamp.toLocaleTimeString('en-US',{timeZone:zone,hour:'numeric',minute:'2-digit'}).toLowerCase();
  }
  return {sunrise:event(-1),sunset:event(1),day:date.toLocaleDateString('en-US',{timeZone:zone,month:'short',day:'numeric'})};
}
