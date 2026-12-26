'use strict'
const board=$('board')
const markers=new Map()
const onBoard=()=>!board.hidden
const placement={
  tools:'boardTools',modes:'boardModes',surface:'blackboard',
  mixLabel:'boardOCR',rowLabel:'boardOCR',autolabel:'boardOCR',recognize:'boardOCR',result:'resultViewport',feedback:'readout',
  discard:'boardActions',commit:'boardActions',editzone:'correction'
}
function correction(show){
  show=show&&onBoard()&&draft().type!=='figure'
  $('correction').hidden=!show
  $('editToggle').setAttribute('aria-expanded',String(show))
  if(onBoard())livePanel.correcting(show)
  if(show)$('code').focus()
  else $('code').blur()
}
function boardQuestion(){
  if(!onBoard())return
  const s=$('boardQuestions')
  s.replaceChildren(...doc.questions.map((item,i)=>new Option(item.title,i)))
  s.selectedIndex=doc.index
  s.title=q().title+' · 已加入 '+q().blocks.length+' 条'
}
function boardSync(){
  if(!onBoard())return
  const b=draft()
  if(b.type==='text')$('result').textContent=b.text
  $('editToggle').hidden=b.type==='figure'
  livePanel.sync(b)
  $('hint2').textContent=b.type==='figure'?'原笔迹会保留在作业中':b.type==='math'?'多行推导请留些行距，按 ⌘↵ 一起加入作业':'一次写一行，点下方校对可直接输入'
}
function preference(){
  host('viewSet',{style:onBoard()?(board.classList.contains('day')?'day':'board'):(board.classList.contains('day')?'paperDay':'paper')}).catch(()=>toast('未能记住显示设置'))
}
function boardMode(enable,remember=true){
  if(active!==null||enable===onBoard())return
  correction(false)
  document.activeElement?.blur()
  if(enable){
    document.querySelector('main').classList.remove('wide')
    for(const [id,parent] of Object.entries(placement)){
      const marker=document.createComment(id)
      markers.set(id,marker);$(id).before(marker);$(parent).append($(id))
    }
  }else{
    for(const [id,marker] of markers)marker.replaceWith($(id))
    markers.clear()
    if(draft().type==='text')$('result').replaceChildren()
    $('hint2').textContent=draft().type==='figure'?'按原笔迹嵌入作业':'用数位笔或鼠标书写，也可以直接在下方输入'
  }
  if(!enable)livePanel.dismiss()
  board.hidden=!enable
  document.body.classList.toggle('onBoard',enable)
  boardQuestion();boardSync();redraw()
  if(!enable){
    document.querySelector('.workspace').scrollTop=0
    const i=q().blocks.length-1
    $(i>=0?'b'+doc.index+'_'+i:'q'+doc.index)?.scrollIntoView({block:'nearest'})
  }
  if(remember)preference()
}
$('boardOpen').onclick=()=>boardMode(true)
$('boardBack').onclick=()=>boardMode(false)
$('boardNext').onclick=()=>$('addQ').click()
$('boardQuestions').onchange=e=>switchQ(e.target.selectedIndex)
$('light').onclick=()=>{board.classList.toggle('day');redraw();preference()}
$('maximize').onclick=()=>host('fullscreen').catch(failure)
$('editToggle').onclick=()=>correction($('correction').hidden)
$('collapse').onclick=()=>correction(false)
document.addEventListener('keydown',e=>{
  if(window.scratchPad?.open||$('dialog').open||e.isComposing||e.defaultPrevented||e.repeat||active!==null)return
  if(e.key==='Escape'&&onBoard()){
    e.preventDefault()
    if(livePanel.escape())return
    if(!$('correction').hidden)correction(false)
    else if(!$('showPreview').disabled&&!$('showPreview').hidden)$('showPreview').click()
    else toast('按 M6 第四排左键或 ⌘B 返回作业页')
  }
})
new ResizeObserver(()=>{if(canvas.clientWidth)redraw()}).observe(canvas)
$('tutor').onclick=()=>host('tutor').catch(failure)
window.openInkBoard=async()=>{
  if(!ready || active!==null || window.scratchPad?.drawing)return
  if(window.scratchPad?.open)await window.scratchPad.toggle()
  boardMode(true,false)
}
start().then(async()=>{
  try{
    const s=await host('viewGet')
    board.classList.toggle('day',s==='day'||s==='paperDay')
    if(ready)boardMode(s==='board'||s==='day',false)
  }catch{if(ready)boardMode(true,false)}
  if(window.inkHost)await window.inkHost('ready')
})
