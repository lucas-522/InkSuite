'use strict'
function makeScratchOCR({paths,view,choose,persist,busy,opened,repaint}){
  const root=$('scratch'),panel=$('sPanel'),out=$('sOutput'),code=$('sCode'),dest=$('sDest')
  const label=s=>$('sFeedback').textContent=s
  const types=['math','text','figure']
  let type='math',selection=[],loop=[],trail=[],armed=false,version=0,running=false
  let manual=false,editing=false,hidden=false,owner=null
  const hasSelection=()=>selection.length>0
  const isFigure=()=>type==='figure'
  const show=()=>{hidden=false;sync()}
  function state(){
    const selected=new Set(selection)
    return {type,loop,selected:paths().flatMap((s,i)=>selected.has(s)?[i]:[]),
      text:code.value,manual,multi:$('sMulti').checked,mixed:$('sMixed').checked}
  }
  function restore(s){
    if(!s||!types.includes(s.type)||typeof s.text!=='string'||!Array.isArray(s.selected)||
      !s.selected.every(i=>Number.isInteger(i)&&paths()[i])||!Array.isArray(s.loop)||
      !s.loop.every(p=>Array.isArray(p)&&p.length===2&&p.every(Number.isFinite)))return
    type=s.type;selection=s.selected.map(i=>paths()[i]);loop=s.loop
    code.value=s.text;manual=!!s.manual;$('sMulti').checked=s.multi!==false;$('sMixed').checked=!!s.mixed
  }
  function target(index=doc.index){
    dest.replaceChildren(...doc.questions.map((v,i)=>new Option(v.title,i)))
    dest.selectedIndex=index;owner=doc
  }
  function open(){
    target()
    sync();label(hasSelection()?'已选 '+selection.length+' 笔':'按 R 圈选识别')
  }
  function close(){
    armed=false;trail=[];editing=false;root.classList.remove('selecting')
    if(running){version++;running=false}
  }
  function block(){
    const {paths:points,widths}=fitInk(selection)
    return {type,paths:points,widths,text:code.value.trim(),manual,...(isFigure()?{variableWidth:true}:{})}
  }
  function sync(){
    const fig=isFigure(),math=type==='math',present=hasSelection()||!!code.value.trim()
    root.querySelectorAll('[data-kind]').forEach(b=>b.classList.toggle('active',b.dataset.kind===type))
    $('sOCR').lastChild.nodeValue=armed?'取消圈选':fig?'圈选插图 R':'识别 R'
    $('sMixLabel').hidden=$('sMultiLabel').hidden=!math
    $('sNew').hidden=!present
    $('sCorrect').hidden=$('sEdit').hidden=$('sCopy').hidden=fig
    $('sSymbols').hidden=!math
    $('sLabel').textContent=running?'识别中…':fig?'插图预览':math?'公式预览':'中文说明'
    code.placeholder=math?'校对 LaTeX 或直接输入公式':'校对汉字或直接输入说明'
    $('sEditor').hidden=fig||!editing
    $('sEdit').classList.toggle('active',editing)
    $('sCorrect').classList.toggle('active',editing)
    $('sPreview').disabled=!present&&!editing
    panel.hidden=armed||hidden||!present&&!editing
    $('sPreview').classList.toggle('active',!panel.hidden)
    $('sCopy').disabled=!code.value.trim()
    out.replaceChildren();out.classList.remove('invalid')
    if(fig&&hasSelection())out.append(drawFigure(block()))
    else if(math&&code.value.trim()){
      try{renderMath(out,code.value)}catch{out.classList.add('invalid');out.textContent='公式格式有误，请打开校对修改。'}
    }else out.textContent=code.value||(running?'正在本机识别…':hasSelection()?'未得到结果，可重新圈选或手动校对。':'在下方输入内容')
    $('sAdd').disabled=armed||running||(fig?!hasSelection():!code.value.trim()||out.classList.contains('invalid'))
  }
  function clearResult(){
    version++;running=false;manual=false;editing=false;code.value=''
    panel.classList.remove('large')
  }
  function reset(){
    clearResult();selection=[];loop=[];hidden=false
    label('按 R 圈选识别');sync();repaint()
  }
  function changed(){
    if(!hasSelection())return
    const remaining=new Set(paths())
    if(selection.some(s=>!remaining.has(s))){
      if(manual){version++;running=false;selection=[];loop=[];label('已保留校对文字');sync()}
      else reset()
    }
  }
  function tool(mode){
    const selecting=mode==='select'
    if(selecting===armed)return
    armed=selecting;trail=[]
    root.classList.toggle('selecting',armed)
    $('sGuide').hidden=!armed
    $('sOCR').setAttribute('aria-pressed',String(armed))
    $('sOCR').setAttribute('aria-label',armed?'取消圈选':isFigure()?'圈选插图 R':'识别 R，按一次后用笔圈选')
    if(armed)document.activeElement?.blur()
    sync();repaint()
  }
  function arm(){
    if(busy())return
    choose(armed?'pen':'select')
  }
  function drag(pos){
    const prev=trail.at(-1)
    if(!prev||Math.hypot(prev[0]-pos[0],prev[1]-pos[1])>=2)trail.push(pos)
  }
  function paint(ctx){
    if(!armed&&!hasSelection())return
    const {x,y,k}=view()
    const pts=armed?trail.map(p=>worldPoint(view(),p)):loop
    if(pts.length<2)return
    ctx.save()
    const light=root.classList.contains('day')
    ctx.strokeStyle=light?'#096a52':'#9df3cc';ctx.fillStyle=light?'#23896710':'#97efc910'
    ctx.lineWidth=1.7/k;ctx.setLineDash([6/k,4/k]);ctx.beginPath()
    for(const [u,v] of pts)ctx.lineTo(u,v)
    ctx.closePath();ctx.fill();ctx.stroke();ctx.restore()
  }
  async function finish(ok){
    const points=trail
    choose('pen')
    if(!ok)return
    const polygon=points.map(p=>worldPoint(view(),p))
    const indices=lassoIndices(paths(),polygon)
    if(!indices.length){toast('没有圈到笔迹，按 R 再试一次');return}
    const next=indices.map(i=>paths()[i])
    if(manual&&code.value.trim()&&!await promptBox('重新圈选？','新结果会替换草稿本里手动校对的内容，原笔迹和作业保留。','重新圈选'))return
    clearResult();selection=next;loop=polygon;hidden=false
    repaint();persist()
    if(isFigure()){sync();label('已选 '+next.length+' 笔');return}
    await recognize()
  }
  async function recognize(){
    if(!hasSelection()||isFigure()||busy())return
    const token=++version
    running=true;label('正在识别 '+selection.length+' 笔');sync()
    try{
      const text=await readInk(block(),type==='math'&&$('sMulti').checked,$('sMixed').checked)
      if(token!==version)return
      code.value=text;manual=false
      label('已识别 '+selection.length+' 笔')
    }catch(e){
      if(token!==version)return
      label('请重圈或校对');toast(String(e.message||e))
    }finally{
      if(token===version){running=false;sync();persist()}
    }
  }
  async function replaceManual(){
    return !manual||!code.value.trim()||await promptBox('替换校对文字？','草稿笔迹和已加入的作业会保留。','继续')
  }
  async function setType(value){
    if(busy()||type===value||!await replaceManual())return
    clearResult();type=value;hidden=false;sync();persist()
    if(hasSelection()&&!isFigure())recognize()
    else label(isFigure()?'圈选原笔迹作为插图':'按 R 圈选识别')
  }
  function correct(){
    if(isFigure()||busy())return
    if(armed)choose('pen')
    editing=!editing;show()
    if(editing&&panel.offsetTop+panel.offsetHeight>panel.parentNode.clientHeight)panel.style.top=Math.max(0,panel.parentNode.clientHeight-panel.offsetHeight-8)+'px'
    if(editing)code.focus()
    else code.blur()
  }
  async function copy(format='latex'){
    if(isFigure()||!code.value.trim())return
    try{await host('copy',{text:previewCopy({type,text:code.value},format)});toast('已复制到剪贴板')}
    catch(e){failure(e)}
  }
  function commit(){
    if(busy()||$('sAdd').disabled||!opened())return
    const item=doc.questions[dest.selectedIndex]
    if(!item||owner!==doc)return
    const entry=block()
    if(entry.text.length>=(type==='math'?16001:80000)||entry.paths.reduce((n,p)=>n+p.length,0)>75000){
      toast('内容过长，请分段圈选');return
    }
    item.blocks.push(entry)
    refresh()
    reset();choose('pen');persist()
    toast('已加入「'+item.title+'」第 '+item.blocks.length+' 条，草稿笔迹已保留')
  }
  function addQuestion(){
    let n=doc.questions.length+1
    while(doc.questions.some(v=>v.title==='第 '+n+' 题'))n++
    doc.questions.push(question(n));target(doc.questions.length-1);refresh()
    toast('加入目标已切换到「'+doc.questions.at(-1).title+'」')
  }
  function key(e){
    if(e.key==='Escape'){
      if(armed){choose('pen');return true}
      if(editing){correct();return true}
      if(!panel.hidden){hidden=true;sync();return true}
    }
    if(e.key==='F15'||e.metaKey&&e.key==='Enter'){commit();return true}
    if(e.key==='F16'){addQuestion();return true}
    if(e.key==='F20'){persist();return true}
    if(e.key==='F18'&&editing){correct();return true}
    if(e.metaKey&&e.shiftKey&&e.code==='KeyC'){copy();return true}
    if(!e.metaKey&&!e.ctrlKey&&!e.altKey&&e.code==='KeyR'){arm();return true}
    return false
  }
  root.querySelectorAll('[data-kind]').forEach(b=>b.onclick=()=>setType(b.dataset.kind))
  $('sMixed').onchange=$('sMulti').onchange=e=>{e.target.blur();persist();if(hasSelection()&&!manual)recognize()}
  $('sPreview').onclick=()=>{if(armed)choose('pen');hidden=!panel.hidden;editing=false;sync()}
  $('sNew').onclick=async()=>{if(await replaceManual()){choose('pen');reset();persist()}}
  $('sOCR').onclick=arm;$('sAdd').onclick=commit
  $('sCorrect').onclick=$('sEdit').onclick=correct
  $('sCopy').onclick=()=>copy()
  $('sHide').onclick=()=>{hidden=true;editing=false;sync()}
  $('sExpand').onclick=out.ondblclick=()=>{panel.classList.toggle('large');panel.style.removeProperty('left');panel.style.removeProperty('top')}
  code.oninput=()=>{version++;running=false;manual=true;sync();persist();label('已保留手动校对')}
  for(const word of ['极大值','极小值','最大值','最小值','单调递增','单调递减']){
    const btn=elem('button',word)
    btn.onclick=()=>{code.setRangeText('\\text{'+word+'}',code.selectionStart,code.selectionEnd,'end');code.focus();code.oninput()}
    $('sSymbols').append(btn)
  }
  const bar=$('sPanelTop')
  let moving
  bar.onpointerdown=e=>{
    if(e.button!==0||e.target.closest('button')||panel.classList.contains('large'))return
    e.preventDefault();bar.setPointerCapture(e.pointerId)
    moving={id:e.pointerId,x:e.clientX-panel.offsetLeft,y:e.clientY-panel.offsetTop}
  }
  bar.onpointermove=e=>{
    if(!moving||moving.id!==e.pointerId)return
    panel.style.left=Math.max(0,Math.min(e.clientX-moving.x,panel.parentNode.clientWidth-panel.offsetWidth))+'px'
    panel.style.top=Math.max(0,Math.min(e.clientY-moving.y,panel.parentNode.clientHeight-panel.offsetHeight))+'px'
  }
  bar.onlostpointercapture=bar.onpointercancel=bar.onpointerup=()=>{moving=null}
  window.addEventListener('resize',()=>{panel.style.removeProperty('left');panel.style.removeProperty('top')})
  function items(preview){
    const list=[[isFigure()?'圈选插图':'圈选识别',arm,'R']]
    if(!isFigure()){
      list.push(['校对内容',correct])
      if(code.value)list.push([type==='math'?'复制 LaTeX':'复制文字',()=>copy(),'⇧⌘C'])
      if(preview&&type==='math'&&code.value)list.push(['复制独立公式',()=>copy('display')],['复制校对原文',()=>copy('raw')])
    }
    list.push(['加入作业',commit,'⌘↵',$('sAdd').disabled],['新增目标题目',addQuestion,'F16'])
    if(preview)list.push(['放大或还原预览','sExpand'],['收起预览','sHide'])
    return list
  }
  return {state,restore,reset,open,close,changed,tool,drag,paint,finish,key,items}
}
