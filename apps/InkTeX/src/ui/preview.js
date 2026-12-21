'use strict'
;(()=>{
  const pane=$('scroller'),prev=$('prevPage'),next=$('nextPage')
  let drag=null,blockClick=false
  function limits(){
    const remaining=pane.scrollHeight-pane.clientHeight
    prev.disabled=pane.scrollTop<=1
    next.disabled=pane.scrollTop>=remaining-1
    pane.classList.toggle('movable',remaining>1)
  }
  function page(n){pane.scrollBy({top:n*Math.max(40,pane.clientHeight-70),behavior:'smooth'})}
  prev.onclick=()=>page(-1)
  next.onclick=()=>page(1)
  pane.addEventListener('scroll',limits,{passive:true})
  const observer=new ResizeObserver(limits)
  observer.observe(pane);observer.observe($('paper'))
  pane.addEventListener('pointerdown',e=>{
    blockClick=false
    pane.classList.toggle('selectable',e.altKey)
    if(e.altKey||e.button!==0||drag||e.target.closest('button,.actions'))return
    const formula=e.target.closest('.formula')
    drag={x:e.clientX,y:e.clientY,top:pane.scrollTop,id:e.pointerId,
      formula,left:formula?.scrollLeft||0,started:false}
  })
  pane.addEventListener('pointermove',e=>{
    if(!drag||e.pointerId!==drag.id)return
    const dx=drag.x-e.clientX,dy=drag.y-e.clientY
    if(!drag.started){
      if(Math.hypot(dx,dy)<6)return
      pane.setPointerCapture(e.pointerId)
      drag.started=blockClick=true
      pane.classList.add('dragging')
    }
    e.preventDefault()
    pane.scrollTop=drag.top+dy
    if(drag.formula)drag.formula.scrollLeft=drag.left+dx
  })
  function finish(e){
    if(drag?.id!==e.pointerId)return
    pane.classList.remove('dragging')
    drag=null
  }
  for(const type of ['pointerup','pointercancel','lostpointercapture'])window.addEventListener(type,finish,true)
  window.addEventListener('blur',()=>{drag=null;pane.classList.remove('dragging')})
  pane.addEventListener('click',e=>{
    if((blockClick&&e.detail!==0)||e.altKey){e.stopImmediatePropagation();e.preventDefault()}
    blockClick=false
  },true)
  limits()
})()
