'use strict';
// Integrate interval telemetry before rounding any displayed boundary.
function totals(run){
  const {samples,milesPerSample:step,zones}=run;
  const elapsed=[0],gain=[0],pulse=[0],zoneTime=zones.map(()=>0);
  for(let i=1;i<samples.length;i++){
    const [ft,pace,bpm]=samples[i],seconds=pace*step;
    elapsed.push(elapsed[i-1]+seconds);
    gain.push(gain[i-1]+Math.max(0,ft-samples[i-1][0]));
    pulse.push(pulse[i-1]+seconds*bpm);
    zoneTime[zones.filter(min=>min<=bpm).length-1]+=seconds;
  }
  const miles=(samples.length-1)*step;
  const seconds=Math.round(elapsed.at(-1));
  let cumulative=0;
  const zonesRounded=zoneTime.map(value=>{
    const start=Math.round(cumulative);cumulative+=value;
    return Math.round(cumulative)-start;
  });
  const splits=Array.from({length:Math.ceil(miles)},(_,i)=>{
    const a=Math.round(i/step),b=Math.min(samples.length-1,Math.round((i+1)/step));
    return {time:Math.round(elapsed[b])-Math.round(elapsed[a]),
      heart:Math.round((pulse[b]-pulse[a])/(elapsed[b]-elapsed[a])),
      gain:Math.round(gain[b])-Math.round(gain[a])};
  });
  return {gain,miles,seconds,splits,zonesRounded,heart:Math.round(pulse.at(-1)/elapsed.at(-1)),
    climb:Math.round(gain.at(-1)),pace:Math.round(seconds/miles)};
}

function setupReports(run){
  const {samples,forecast,milesPerSample:step}=run;
  const {gain,miles,seconds,splits,zonesRounded,heart,climb,pace}=totals(run);
  const planned=Math.round(miles*run.plannedPace/60);
  const slopes=samples.slice(1).map((row,i)=>(row[0]-samples[i][0])/(5280*step)*100);
  const steep=Math.max(...slopes);
  const fmt=(value,unit)=>value+' '+unit;
  const facts=(id,items)=>{
    const list=$(id);list.replaceChildren();
    for(const [name,value,best] of items){
      const group=document.createElement('div');
      const dt=document.createElement('dt'),dd=document.createElement('dd');
      dt.textContent=name;
      if(best)group.className='best';
      group.append(dt,dd);list.append(group);
      dd.id=list.id+list.children.length;
      write('#'+dd.id,value);
    }
  };
  const toggle=(id,update)=>{
    const buttons=Array.from($(id).children);
    buttons.forEach((el,i)=>el.onclick=()=>{
      buttons.forEach(b=>b.ariaPressed=String(b===el));update(i);
    });
    update(0);
  };
  write('#park',run.park);
  $('#map').href='https://maps.apple.com/?q='+encodeURIComponent(run.park+', '+run.city);
  const [first,...rest]=run.route.split(' ');
  write('#first',first);write('#last',rest.join(' '));
  facts('#planFacts',[['Miles',miles.toFixed(1)],['Minutes',planned],['Climb · ft',climb],['Finish',minutes(run.startMinutes+planned)]]);
  toggle('#options',alt=>{
    const info=$('#courseInfo');info.replaceChildren();
    const lines=alt?run.alternates.map(r=>[r.name,r.miles+' mi · '+r.minutes+' min · '+r.climb+' ft up']):[
      [forecast.now+'–'+forecast.end+'°F',run.surface.split(',')[0]+' · '+run.shadePercent+'% shade'],
      ['Steepest grade',steep.toFixed(1)+'% at '+((slopes.indexOf(steep)+1)*step).toFixed(1)+' mi'],
      ['Water at '+run.water.toLowerCase(),'Restrooms at '+run.restrooms.toLowerCase()]
    ];
    for(const [lead,detail] of lines){
      const row=document.createElement('div'),bold=document.createElement('strong');
      bold.textContent=lead;row.append(bold,'  ·  '+detail);info.append(row);
    }
  });

  write('#resultName',run.route);
  write('#distance',miles.toFixed(2)+' mi');
  write('#time',minutes(seconds));
  facts('#averages',[['Avg pace · /mi',minutes(pace)],['Avg bpm',heart],['Climb · ft',climb]]);
  const fastest=Math.min(...splits.map(s=>s.time));
  toggle('#analysis',zones=>{
    $('#breakdown').classList.toggle('zones',!!zones);
    facts('#breakdown',zones?zonesRounded.map((s,i)=>['Zone '+(i+1),minutes(s)]).filter((_,i)=>zonesRounded[i]):
      splits.map((s,i)=>['Mile '+(i+1)+(s.time===fastest?' · best':''),minutes(s.time),s.time===fastest]));
  });
  const difference=run.usualPace-pace,heartDelta=run.usualHeart-heart;
  $('#insight').textContent=difference+' sec/mi faster at '+heartDelta+' bpm below usual. Walk 20 min tomorrow after a fast final mile.';
  $('#share').onclick=async()=>{
    const text=run.route+' · '+miles.toFixed(2)+' mi in '+minutes(seconds)+' · '+climb+' ft up';
    try{
      if(navigator.share)await navigator.share({text});
      else{await navigator.clipboard.writeText(text);write('#share','Copied')}
    }catch(e){if(e.name!=='AbortError')write('#share','Retry share')}
  };

  // Each strand is a smoothed version of the same series, sharing the
  // distance axis. Keep the actual sample at the cursor on the front edge.
  function ribbon(c,values,y,height,color,reverse=false){
    const lo=Math.min(...values),hi=Math.max(...values);
    const points=values.map(v=>y+height*(reverse?(v-lo):(hi-v))/(hi-lo||1));
    c.strokeStyle=color;
    for(let j=58;j>=0;j--){
      const u=j/58,sigma=1.6+u*6;
      c.beginPath();
      for(let i=0;i<values.length;i++){
        let sum=0,den=0;
        for(let k=Math.max(0,i-18);k<=Math.min(values.length-1,i+18);k++){
          const a=Math.exp(-.5*((k-i)/sigma)**2);
          sum+=a*points[k];den+=a;
        }
        const x=393*i/(values.length-1);
        const yy=sum/den+u*height*(.19+.16*Math.sin(x*.04-3*u));
        if(i)c.lineTo(x,yy);else c.moveTo(x,yy);
      }
      c.globalAlpha=.044+.2*Math.pow(Math.cos(u*4.1),6);
      c.lineWidth=.73;c.stroke();
    }
    c.globalAlpha=1;
    return points.map((_,i)=>{
      let v=0,n=0;
      for(let k=Math.max(0,i-8);k<=Math.min(i+8,points.length-1);k++){
        const a=Math.exp(-.5*((k-i)/1.6)**2);v+=a*points[k];n+=a;
      }
      return v/n;
    });
  }
  const ctx=id=>{
    const c=$(id).getContext('2d');c.setTransform(3,0,0,3,0,0);
    c.clearRect(0,0,393,c.canvas.height/3);return c;
  };
  const trace=$('#trace');
  let index=run.liveSample;
  trace.ariaValueMin='1';trace.ariaValueMax=String(samples.length-1);
  const chart=document.createElement('canvas');chart.width=1179;chart.height=507;
  let channels;
  function select(k){
    index=Math.max(1,Math.min(samples.length-1,k));
    trace.ariaValueNow=String(index);
    const x=90+303*index/(samples.length-1),c=ctx('#trace');
    if(!channels){
      const bg=chart.getContext('2d');bg.scale(3,3);
      channels=[ribbon(bg,samples.map(a=>a[1]),6,35,'#0b6b45',true),
        ribbon(bg,samples.map(a=>a[2]),62,34,'#06281a'),
        ribbon(bg,gain,117,33,'#258f54')];
    }
    c.drawImage(chart,90,0,303,169);
    c.fillStyle='#494548';c.font='450 14px Geist';
    ['Pace','Heart rate','Climb'].forEach((name,i)=>c.fillText(name,16,34+i*54));
    c.fillStyle='#f44426';c.fillRect(x-1,0,2,169);
    c.strokeStyle='#f7f3f4';c.lineWidth=1.4;
    for(const points of channels){
      c.beginPath();c.arc(x,points[index],4.5,0,Math.PI*2);c.fill();c.stroke();
    }
    const reading=[fmt((step*index).toFixed(2),'mi'),minutes(samples[index][1])+' /mi',
      fmt(samples[index][2],'bpm'),fmt(Math.round(gain[index]),'ft up')].join('  ·  ');
    $('#reading').textContent=reading;trace.ariaValueText=reading;
  }
  function scrub(e){
    const rect=trace.getBoundingClientRect();
    select(Math.round((samples.length-1)*((e.clientX-rect.left)*393/rect.width-90)/303));
  }
  trace.onpointerdown=e=>{trace.setPointerCapture(e.pointerId);scrub(e)};
  trace.onpointermove=e=>{if(trace.hasPointerCapture(e.pointerId))scrub(e)};
  trace.onkeydown=e=>{
    if(['ArrowLeft','ArrowRight'].includes(e.key)){
      e.preventDefault();select(index+(e.key==='ArrowLeft'?-1:1));
    }
  };
  return screen=>{
    const isRoute=screen==='#route';
    const point=$(isRoute?'#plan .point':'#recap .point');
    orb??=createOrb();
    orb(point.getContext('2d'),48,48,48,3);
    if(isRoute)ribbon(ctx('#profile'),samples.map(a=>a[0]),21,90,'#096840');
    else{
      write('time',minutes(run.startMinutes+Math.floor(seconds/60)));
      select(index);
    }
  };
}
