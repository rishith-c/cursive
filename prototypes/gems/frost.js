// A6 changes only the material. Keep all type, controls and their positions from A4.
function frostComparison(){
 for(const [id,material,caption] of [
  ['place','before','1   Original gradient'],
  ['place','edge','2   Glass edge'],
  ['place','full','3   Full glass'],
  ['sky','full','4   Full glass at sunrise']
 ]){
  mount(id)
  const phone=main.lastElementChild
  if(material!=='before'){
   phone.classList.add('a6',material)
   el(phone,'.hero').insertAdjacentHTML('beforeend',
    '<div class="pane" aria-hidden="true"><i></i><i></i><i></i><i></i></div>')
  }
  const frame=document.createElement('figure')
  const label=document.createElement('figcaption')
  label.textContent=caption
  frame.append(label,phone)
  main.append(frame)
 }
}
