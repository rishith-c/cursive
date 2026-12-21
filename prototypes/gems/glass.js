// A7 first white preview. The selected A6 glass is the transition to paper.
function installGlass(phone,end){
 const id=phone.classList[0], hero=phone.querySelector('.hero')
 phone.classList.add('a6','full')
 const top={place:259,sky:232,discover:108,results:100,ticket:76,invite:132}[id]??Math.max(76,end-116)
 phone.style.setProperty('--edge',end+'px')
 phone.style.setProperty('--start',top+'px')
 phone.style.setProperty('--paper-start',Math.min(top+68,322)+'px')
 hero.dataset.start=end
 hero.insertAdjacentHTML('beforeend','<div class="pane" aria-hidden="true"><i></i><i></i><i></i><i></i></div>')
}
