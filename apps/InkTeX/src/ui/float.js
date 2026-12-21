'use strict'
function previewCopy(block,format='latex'){
  const text=block.text.trim()
  if(block.type!=='math'||format==='raw')return block.text
  const aligned=alignMath(text)
  return format==='display'?'\\[\n'+aligned+'\n\\]':aligned
}
function fitContent(width,height,contentWidth,contentHeight){
  const w=Math.max(1,width-28),h=Math.max(1,height-20)
  return Math.min(1,w/Math.max(1,contentWidth),h/Math.max(1,contentHeight))
}
if(typeof module!=='undefined')module.exports={previewCopy,fitContent}
const livePanel=typeof document==='undefined'?null:(()=>{
  const panel=$('livePreview'),hostArea=$('blackboard'),view=$('resultViewport')
  const bar=$('previewBar'),toggle=$('showPreview')
  const gap=12
  let ratio=.41,px=1,py=1,enlarged=false,closed=false,hasContent=false,editing=false,gesture=null
  const clamp=(n,l=0,u=1)=>Math.min(u,Math.max(l,n))
  function fit(){
    if(panel.hidden||!onBoard())return
    const result=$('result')
    if(!view.contains(result))return
    // Measure the natural KaTeX box, not a previous transformed rectangle.
    const scale=fitContent(view.clientWidth,view.clientHeight,
      Math.max(result.offsetWidth,result.scrollWidth),Math.max(result.offsetHeight,result.scrollHeight))
    result.style.setProperty('--fit',scale)
  }
  function position(){
    if(panel.hidden||!onBoard())return
    const w=hostArea.clientWidth,h=hostArea.clientHeight
    if(w<32||h<32)return
    let k=enlarged ? .82 : ratio
    if(editing)k=Math.min(k,.53)
    const size=previewFrame(w,h,k)
    const x=editing?1:enlarged ? .5 : px,y=editing?1:enlarged ? .5 : py
    Object.assign(panel.style,{width:size.width+'px',height:size.height+'px',
      left:gap+Math.max(0,w-2*gap-size.width)*x+'px',
      top:gap+Math.max(0,h-2*gap-size.height)*y+'px'})
    board.style.setProperty('--preview-space',size.width+'px')
    panel.classList.toggle('enlarged',enlarged)
    const label=enlarged?'还原预览':'放大预览'
    $('zoomPreview').title=label;$('zoomPreview').setAttribute('aria-label',label)
    fit()
  }
  function redrawPanel(){
    panel.hidden=closed||!hasContent
    toggle.hidden=draft().type==='figure'
    toggle.disabled=!hasContent
    toggle.setAttribute('aria-expanded',String(!panel.hidden))
    toggle.title=panel.hidden?'显示识别预览':'收起识别预览'
    if(panel.hidden)board.style.removeProperty('--preview-space')
    else position()
  }
  function sync(b){
    const math=b.type==='math'
    hasContent=b.type!=='figure'&&!!b.text.trim()
    if(!hasContent)enlarged=false
    $('result').classList.toggle('prose',b.type==='text')
    const label=math?'复制 LaTeX':'复制文字'
    $('quickCopy').querySelector('span').textContent=label
    $('quickCopy').title=label+'　⌘⇧C'
    $('quickCopy').setAttribute('aria-label',label)
    redrawPanel()
  }
  function correcting(show){
    editing=show
    if(show)enlarged=false
    $('quickEdit').setAttribute('aria-expanded',String(show))
    position()
  }
  function toggleSize(){
    if(editing)correction(false)
    enlarged=!enlarged
    redrawPanel()
  }
  async function copy(format){
    if(!hasContent||!onBoard())return
    try{
      const b=draft()
      await host('copy',{text:previewCopy(b,format)})
      toast(b.type==='text'?'已复制文字':format==='raw'?'已复制校对框原文':format==='display'?'已复制带定界符的公式':'已复制 LaTeX')
    }catch(e){failure(e)}
  }
  function begin(e){
    if(e.button!==0||e.target.closest('button')||editing||enlarged||gesture)return
    e.preventDefault()
    const box=panel.getBoundingClientRect(),area=hostArea.getBoundingClientRect()
    gesture={id:e.pointerId,x:e.clientX,y:e.clientY,left:box.left-area.left,top:box.top-area.top,
      width:box.width,height:box.height,resize:e.currentTarget===$('resizePreview')}
    e.currentTarget.setPointerCapture(e.pointerId);panel.classList.add('moving')
  }
  function move(e){
    if(e.pointerId!==gesture?.id)return
    const g=gesture,w=hostArea.clientWidth,h=hostArea.clientHeight
    const dx=e.clientX-g.x,dy=e.clientY-g.y
    let left=g.left+dx,top=g.top+dy,width=g.width,height=g.height
    if(g.resize){
      const delta=-(dx*w+dy*h)/(w*w+h*h)
      const maxRatio=Math.min(.86,(g.left+g.width-gap)/w,(g.top+g.height-gap)/h)
      const size=previewFrame(w,h,clamp(g.width/w+delta,.24,maxRatio))
      width=size.width;height=size.height;ratio=width/w
      left=g.left+g.width-width;top=g.top+g.height-height
    }
    px=clamp((left-gap)/Math.max(1,w-2*gap-width))
    py=clamp((top-gap)/Math.max(1,h-2*gap-height))
    position()
  }
  function end(e){
    if(e&&gesture?.id!==e.pointerId)return
    gesture=null;panel.classList.remove('moving')
  }
  for(const part of [bar,$('resizePreview')]){
    part.onpointerdown=begin;part.onpointermove=move
    part.onpointerup=part.onpointercancel=part.onlostpointercapture=end
  }
  function escape(){
    if(enlarged){toggleSize();return true}
    return false
  }
  function dismiss(){
    end()
    enlarged=false;editing=false
    $('result').style.removeProperty('--fit')
    $('result').classList.remove('prose')
  }
  $('quickCopy').onclick=()=>copy('latex')
  function reset(){px=py=1;ratio=.41;enlarged=false;redrawPanel()}
  $('quickEdit').onclick=()=>correction(!editing)
  $('zoomPreview').onclick=view.ondblclick=toggleSize
  $('hidePreview').onclick=()=>{closed=true;enlarged=false;redrawPanel()}
  toggle.onclick=()=>{closed=!closed;enlarged=false;redrawPanel()}
  document.addEventListener('keydown',e=>{
    if(window.scratchPad?.open||!onBoard()||$('dialog').open||e.isComposing)return
    if(e.metaKey&&e.shiftKey&&e.code==='KeyC'&&hasContent){e.preventDefault();copy('latex')}
  })
  window.addEventListener('blur',()=>end())
  new ResizeObserver(position).observe(hostArea)
  new ResizeObserver(fit).observe($('result'))
  document.fonts.addEventListener('loadingdone',fit)
  return {sync,correcting,escape,dismiss,reset,copy}
})()
