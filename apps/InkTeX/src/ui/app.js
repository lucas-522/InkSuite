'use strict'
const $=id=>document.getElementById(id)
const host=(op,data={})=>window.inkHost?window.inkHost(op,data):window.webkit.messageHandlers.host.postMessage({op,...data})
const glyphs={
  hand:'M6 12V6a1.6 1.6 0 0 1 3.2 0v5-7a1.6 1.6 0 0 1 3.2 0v7-6a1.6 1.6 0 0 1 3.2 0v7-4a1.6 1.6 0 0 1 3.2 0v7a7 7 0 0 1-7 7h-.6a7 7 0 0 1-5.4-3L2 13a1.6 1.6 0 0 1 2.5-2l1.5 1',
  grip:'M9 6h.1M15 6h.1M9 12h.1M15 12h.1M9 18h.1M15 18h.1',
  minus:'M5 12h14',preview:'M3 4h18v16H3ZM11 11h7v6h-7Z',reset:'M3 4v6h6M3 10a9 9 0 1 1 1 7',
  display:'M6 3H3v18h3M18 3h3v18h-3M8 10h8M8 14h8',raw:'M4 6h16M4 12h16M4 18h9',

  back:'M15 5l-7 7 7 7',up:'M5 15l7-7 7 7',down:'M5 9l7 7 7-7',board:'M3 4h18v13H3ZM8 21h8m-4-4v4M6 13l4-4 3 3 4-5',
  sun:'M16.5 12a4.5 4.5 0 1 1-9 0 4.5 4.5 0 1 1 9 0M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5',
  plus:'M12 4v16 M4 12h16',add:'M4 12h16 M13 5l7 7-7 7',folder:'M3 18V5h7l2 3h9v11H3Z M3 12h18',
  pen:'M4 20l1-5L17 3l4 4L9 19z M14 6l4 4',eraser:'M10 20l-7-7L14 2l8 8-10 10H10Zm-2-12 8 8M11 20h10',
  undo:'M9 5l-6 6 6 6 M4 11h10q7 0 7 8',redo:'M15 5l6 6-6 6 M20 11H10q-7 0-7 8',
  trash:'M3 6h18M9 6V3h6v3 M5 6l1 15h12l1-15M10 10v7m4-7v7',save:'M4 3h13l4 4v14H4Z M8 3v6h8V3M8 21v-8h9v8',
  help:'M12 21a9 9 0 1 1 0-18 9 9 0 0 1 0 18M9.8 9a2.4 2.4 0 1 1 3 2.4Q12 12 12 14 M12 17v-.3',
  download:'M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4',code:'M7 6l-5 6 5 6M17 6l5 6-5 6M14 3l-4 18',
  copy:'M9 9h12v12H9z M5 15H3V3h12v2',scan:'M3 9V3h6m6 0h6v6M3 15v6h6m6 0h6v-6M6 12h12',
  expand:'M4 10V4h6m4 0h6v6M4 14v6h6m4 0h6v-6',book:'M3 4q6-1 9 2 3-3 9-2v15q-6-1-9 2-3-3-9-2zM12 6v15'
}
document.querySelectorAll('[data-ico]').forEach(el=>{
  el.insertAdjacentHTML('afterbegin','<svg aria-hidden="true" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="'+glyphs[el.dataset.ico]+'"/></svg>')
  if(el.title)el.setAttribute('aria-label',el.title)
})
const elem=(tag,text,cls)=>{let e=document.createElement(tag);e.textContent=text;if(cls)e.className=cls;return e}
const clone=x=>JSON.parse(JSON.stringify(x))
const emptyBlock=(type='math')=>({type,text:'',paths:[],widths:[]})
const question=n=>({title:'第 '+n+' 题',blocks:[],draft:emptyBlock(),edit:-1})
const fields=['title','course','name','number','date']
function fresh(){return {version:1,meta:{title:'数学作业',name:'',number:'',course:'',date:new Date().toLocaleDateString('sv-SE')},questions:[question(1)],index:0,auto:true}}
let doc=fresh(),q=()=>doc.questions[doc.index],draft=()=>q().draft
let undo=[],redo=[],active=null,tool='pen',width=1.9,rev=0,autoTimer,msgTimer,manual=false,working=false,pending=null,saveSeq=0,ready=false
const has=b=>!!(b.text.trim()||b.paths.length)
const count=()=>doc.questions.reduce((n,v)=>n+v.blocks.length,0)
function toast(msg){clearTimeout(msgTimer);$('toast').textContent=msg;msgTimer=setTimeout(()=>$('toast').textContent='',3200)}
async function promptBox(title,body,accept='确定',cancel='取消'){
  const modal=$('dialog')
  if(modal.open)return false
  closeActions()
  modal.classList.toggle('keys',body instanceof Node)
  $('dialogTitle').textContent=title;$('dialogBody').replaceChildren(body)
  $('agree').textContent=accept;$('cancel').hidden=!cancel;$('cancel').textContent=cancel
  return new Promise(resolve=>{
    modal.oncancel=e=>{e.preventDefault();modal.close('no')}
    $('agree').onclick=()=>modal.close('yes');$('cancel').onclick=()=>modal.close('no')
    modal.onclose=()=>resolve(modal.returnValue==='yes');modal.showModal();$('agree').focus({preventScroll:true})
  })
}
function failure(err){return promptBox('操作未完成',String(err.message||err),'知道了','')}
function serializeDoc(value){
  validate(value)
  return JSON.stringify(value)
}
function save(){
  if(!ready)return
  let n=++saveSeq
  $('status').textContent='保存中…'
  let text
  try{text=serializeDoc(doc)}catch(e){$('status').textContent='内容超限，未保存';return}
  host('save',{text}).then(()=>{if(n===saveSeq)$('status').textContent='已存到本机'}).catch(e=>{
    if(n===saveSeq){$('status').textContent='保存失败，请检查文件';toast(String(e.message||e))}
  })
}
const canvas=$('canvas'),ctx=canvas.getContext('2d')
let liveView=null,strokeTool=null,strokeWeight=null
function line(context,pts,w){
  if(!pts.length)return
  context.lineCap=context.lineJoin='round';context.lineWidth=w;context.beginPath()
  context.moveTo(...pts[0]);if(pts.length===1)context.lineTo(pts[0][0]+.05,pts[0][1])
  for(let i=1;i<pts.length;i++)context.lineTo(...pts[i])
  context.stroke()
}
function redraw(){
  const b=draft(),r=canvas.getBoundingClientRect()
  if(r.width&&r.height){
    const pixelRatio=Math.min(devicePixelRatio||1,3200/r.width,2000/r.height)
    const w=Math.round(r.width*pixelRatio),h=Math.round(r.height*pixelRatio)
    if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h}
    const view=liveView||projection(r.width,r.height,b)
    const a=w/view.w,d=h/view.h
    ctx.resetTransform();ctx.clearRect(0,0,w,h)
    ctx.setTransform(a*view.scale,0,0,d*view.scale,a*view.dx,d*view.dy)
    ctx.strokeStyle=onBoard()&&!board.classList.contains('day')?'#f5faf5':'#152936'
    b.paths.forEach((p,i)=>line(ctx,p,b.widths[i]))
  }
  $('guide').hidden=!!b.paths.length
  $('wipe').disabled=!b.paths.length;$('undo').disabled=!undo.length;$('redo').disabled=!redo.length
  $('recognize').disabled=!b.paths.length||working
}
function inkPNG(b=draft()){
  // OCR always receives dark strokes with a white margin, including on the chalkboard.
  const dest=document.createElement('canvas');dest.width=1984;dest.height=1024
  const cx=dest.getContext('2d');cx.fillStyle='white';cx.fillRect(0,0,dest.width,dest.height)
  cx.setTransform(2,0,0,2,32,32);cx.strokeStyle='#152936'
  b.paths.forEach((p,i)=>line(cx,p,b.type==='math'?3.15:Math.max(2,b.widths[i])))
  return dest.toDataURL().split(',')[1]
}
function setTool(t){
  tool=t;for(const id of ['pen','eraser'])$(id).classList.toggle('active',id===t)
  canvas.style.cursor=t==='pen'?'crosshair':'cell'
}
function setWidth(v){
  if(!Number.isFinite(v)||v<.6||v>8)return
  width=Math.round(v*10)/10
  $('penSize').value=String(width)
  $('sizeValue').value=width.toFixed(1)
  $('tipDot').style.setProperty('--diameter',Math.max(1.4,width*1.55)+'px')
}
function snapshot(){let b=draft();return {paths:b.paths.slice(),widths:b.widths.slice()}}
function remember(){undo.push(snapshot());if(undo.length>90)undo.shift();redo=[]}
function step(from,to){if(!from.length||active)return;to.push(snapshot());Object.assign(draft(),from.pop());inkChanged()}
function invalidate(){++rev;clearTimeout(autoTimer);pending=null}
function inkChanged(){
  invalidate();redraw();save()
  const b=draft()
  if(b.type==='figure'){output();return}
  if(!b.paths.length){$('feedback').textContent=b.text?'画布已空，校对文字已保留':'';return}
  if(doc.auto&&!manual){$('feedback').textContent='停笔后自动识别';autoTimer=setTimeout(()=>recognize(false),1000)}
  else $('feedback').textContent=manual?'已保留修改，可手动重新识别':'写完后点击识别笔迹'
}
function point(ev){
  let r=canvas.getBoundingClientRect()
  return boardPoint(ev.clientX-r.left,ev.clientY-r.top,r.width,r.height,liveView)
}
function trace(ev){
  const b=draft(),p=point(ev)
  if(strokeTool==='pen'){
    let stroke=b.paths.at(-1),last=stroke.at(-1)
    if(!last||Math.hypot(p[0]-last[0],p[1]-last[1])>1.3){
      stroke.push(p)
      if(strokeWeight)b.widths[b.widths.length-1]=strokeWeight(ev)
    }
  }else{
    for(let j=b.paths.length-1;j>=0;j--){
      const path=b.paths[j]
      if(path.some(([x,y],i)=>{
        const [u,v]=path[Math.max(0,i-1)],dx=x-u,dy=y-v,t=Math.min(1,Math.max(0,((p[0]-u)*dx+(p[1]-v)*dy)/(dx*dx+dy*dy||1)))
        return Math.hypot(p[0]-u-dx*t,p[1]-v-dy*t)<16
      })){b.paths.splice(j,1);b.widths.splice(j,1)}
    }
  }
}
canvas.onpointerdown=e=>{
  const inverted=e.pointerType==='pen'&&e.button===5
  if(active!==null||(!inverted&&e.button!==0)||e.ctrlKey||!ready||window.inkPen?.ignore(e))return
  strokeTool=inverted?'eraser':tool
  strokeWeight=window.inkPen?.weight(e,width)
  if(onBoard())board.classList.add('inking')
  e.preventDefault();correction(false);document.activeElement?.blur();invalidate();active=e.pointerId;canvas.setPointerCapture(active);remember()
  const r=canvas.getBoundingClientRect()
  normalizeBoard(draft(),projection(r.width,r.height,draft()))
  liveView=projection(r.width,r.height,{paths:[]})
  if(strokeTool==='pen'){
    if(draft().type==='figure'&&!draft().paths.length)draft().variableWidth=true
    draft().paths.push([]);draft().widths.push(width)
  }
  trace(e);redraw()
}
canvas.onpointermove=e=>{
  if(active!==e.pointerId)return
  let batch=e.getCoalescedEvents?.()||[]
  for(let v of batch.length?batch:[e])trace(v)
  redraw()
}
canvas.onlostpointercapture=canvas.onpointercancel=canvas.onpointerup=e=>{
  if(active!==e.pointerId)return
  if(e.type==='pointerup')trace(e)
  active=null;liveView=null;strokeTool=strokeWeight=null;board.classList.remove('inking');inkChanged()
}
$('undo').onclick=()=>step(undo,redo);$('redo').onclick=()=>step(redo,undo)
$('wipe').onclick=()=>{remember();Object.assign(draft(),{paths:[],widths:[]});inkChanged()}
$('pen').onclick=()=>setTool('pen');$('eraser').onclick=()=>setTool('eraser')
$('penSize').oninput=e=>{setWidth(e.target.valueAsNumber);setTool('pen')}
$('penSize').onchange=e=>{
  setWidth(e.target.valueAsNumber);setTool('pen');e.target.blur()
  host('penSet',{width}).catch(()=>toast('未能保存笔粗偏好'))
}
$('multi').onchange=e=>{
  e.target.blur()
  invalidate()
  if(draft().paths.length&&!manual)recognize(false)
  else $('feedback').textContent=manual?'已保留校对文字，点识别笔迹重新识别':e.target.checked?'分行书写，自动对齐':'整块识别'
}
$('mixed').onchange=e=>{
  e.target.blur();invalidate()
  if(draft().paths.length&&!manual)recognize(false)
  else if(e.target.checked)toast('混排试用 · 汉字和公式之间请留一字空隙')
}
function readInk(b,autoRows,mixed=$('mixed').checked){
  if(b.type==='text'&&window.inkHost)return host('recognize',{mode:'text',multi:JSON.stringify({paths:b.paths})})
  const png=inkPNG(b)
  if(b.type==='math'&&mixed)return host('recognize',{mode:'math',png,mixed:true,multi:JSON.stringify({paths:b.paths,png,autoRows})})
  const request=autoRows?{mode:b.type,png:'',multi:JSON.stringify({paths:b.paths,png})}:{mode:b.type,png}
  return host('recognize',request)
}
async function recognize(explicit){
  const b=draft()
  if(!b.paths.length||b.type==='figure')return
  if(working){pending=rev;return}
  if(explicit&&b.text&&manual&&!await promptBox('重新识别？','新的识别结果将替换校对框中的文字。','重新识别'))return
  invalidate();let token=rev;working=true;$('recognize').disabled=true;$('feedback').textContent='正在本机识别…'
  try{
    const autoRows=b.type==='math'&&$('multi').checked
    let text=await readInk(b,autoRows)
    if(token!==rev||draft()!==b)return
    b.text=text;b.manual=false;manual=false;$('code').value=text
    const n=text.split('\n').length
    $('feedback').textContent=autoRows&&n>1?'已识别 '+n+' 行，请核对':'已识别，请核对后加入作业'
    output();save()
  }catch(e){if(token===rev)$('feedback').textContent=String(e.message||e)}
  finally{working=false;redraw();if(pending===rev)recognize(false)}
}
$('recognize').onclick=()=>recognize(true)
$('auto').onchange=e=>{doc.auto=e.target.checked;inkChanged()}
function renderMath(target,s){
  katex.render(alignMath(s),target,{displayMode:true,trust:false,strict:'ignore',throwOnError:true,maxSize:20,maxExpand:600})
}
function output(){
  const b=draft(),out=$('result')
  out.replaceChildren();out.classList.remove('invalid')
  if(b.type==='math'&&b.text.trim()){
    try{renderMath(out,b.text)}
    catch(e){out.classList.add('invalid');out.textContent=e.message.replace('KaTeX parse error:','公式有误：')}
  }
  boardSync();$('copy').disabled=!b.text
  $('commit').disabled=b.type==='figure'?!b.paths.length:!b.text.trim()||out.classList.contains('invalid')
}
function typed(){
  if($('code').value.length>=80000){
    $('code').value=draft().text
    return toast('单条内容过长，请拆分为多条')
  }
  invalidate();draft().text=$('code').value;manual=!!draft().text;draft().manual=manual
  $('feedback').textContent=manual?'正在手动校对，笔迹不会覆盖输入':''
  output();save()
}
$('code').oninput=typed
$('copy').onclick=()=>host('copy',{text:draft().text}).then(()=>toast('已复制'))
for(let [label,template] of Object.entries({'分式':'\\frac{|}{}','√':'\\sqrt{|}','x²':'^{|}','xᵢ':'_{|}','∫':'\\int_{|}^{}','∑':'\\sum_{|}^{}','∞':'\\infty |','≤':'\\leq |','⇒':'\\Rightarrow |','矩阵':'\\begin{pmatrix}| & \\\\ & \\end{pmatrix}'})){
  let btn=elem('button',label);btn.onclick=()=>{
    let box=$('code'),pos=box.selectionStart+template.indexOf('|')
    box.setRangeText(template.replace('|',''),box.selectionStart,box.selectionEnd,'end')
    box.focus();box.setSelectionRange(pos,pos);typed()
  };$('symbols').append(btn)
}
for(const word of ['极大值','极小值','最大值','最小值']){
  const btn=elem('button',word)
  btn.onclick=()=>{
    const box=$('code')
    box.setRangeText('\\text{'+word+'}',box.selectionStart,box.selectionEnd,'end')
    box.focus();typed()
  }
  $('symbols').append(btn)
}
function editor(){
  correction(false);board.classList.remove('inking');liveView=null;invalidate();active=null;undo=[];redo=[];setTool('pen')
  const b=draft(),fig=b.type==='figure',math=b.type==='math'
  manual=!!b.manual||!!b.text
  $('mixLabel').hidden=$('rowLabel').hidden=!math;$('auto').checked=doc.auto;$('autolabel').hidden=fig;$('recognize').hidden=fig;$('editzone').hidden=fig;$('symbols').hidden=!math
  document.querySelectorAll('[data-mode]').forEach(e=>e.classList.toggle('active',e.dataset.mode===b.type))
  $('qname').value=q().title;$('qname').style.width=Math.max(5,q().title.length+1)+'em'
  $('hint').textContent=fig?'画一幅示意图':math?'在这里手写公式':'在这里写中文说明'
  $('hint2').textContent=fig?'按原笔迹嵌入作业':'用数位笔或鼠标书写，也可以直接在下方输入'
  $('editorlabel').textContent=math?'LaTeX 校对':'中文校对'
  $('code').placeholder=math?'输入公式主体，不加 $。多行推导按等号对齐':'输入证明、思路或结论。公式请单独添加。'
  $('code').value=b.text
  $('feedback').textContent=fig?'原笔迹导出为矢量图':b.text?'可直接修改文字，或点识别笔迹重新识别':math?'分行书写，自动对齐':'建议一次写一行短句'
  $('commit').lastChild.nodeValue=q().edit>=0?'更新本条　⌘↵':'加入作业　⌘↵'
  $('discard').textContent=q().edit>=0?'取消修改':'放弃本条'
  redraw();output()
}
function switchQ(i){doc.index=i;document.querySelector('main').classList.remove('wide');editor();refresh();document.querySelector('.workspace').scrollTop=0;$('q'+i)?.scrollIntoView({block:'nearest'})}
function resetBlock(type=draft().type){q().draft=emptyBlock(type);q().edit=-1;editor();refresh()}
document.querySelectorAll('[data-mode]').forEach(e=>e.onclick=async()=>{
  if(e.dataset.mode===draft().type)return
  if((has(draft())||q().edit>=0)&&!await promptBox('切换内容类型？','这会放弃当前未加入的修改，已加入的内容会保留。','放弃并切换'))return
  resetBlock(e.dataset.mode)
})
$('discard').onclick=async()=>{
  if(!has(draft())||await promptBox('放弃当前输入？','未加入作业的笔迹和文字会被清空。','放弃'))resetBlock()
}
$('commit').onclick=async()=>{
  let b=draft()
  if($('commit').disabled)return
  if(b.type!=='figure'&&(working||autoTimer&&$('feedback').textContent==='停笔后自动识别')){
    if(!await promptBox('笔迹还在识别','要直接使用当前校对框内容吗？','使用校对内容'))return
  }
  b.text=b.text.trim();let i=q().edit>=0?q().edit:q().blocks.length
  q().blocks[i]=clone(b);resetBlock();if(onBoard())toast(q().title+' · 已保存第 '+(i+1)+' 条');$('b'+doc.index+'_'+i)?.scrollIntoView({block:'nearest'})
}
function drawFigure(b){
  let svg=document.createElementNS('http://www.w3.org/2000/svg','svg')
  svg.setAttribute('class','drawing')
  let x=960,y=480,r=0,d=0
  b.paths.forEach((line,i)=>{
    let path=document.createElementNS(svg.namespaceURI,'path')
    for(let [a,c] of line){x=Math.min(x,a);y=Math.min(y,c);r=Math.max(r,a);d=Math.max(d,c)}
    path.setAttribute('d','M'+line.map(p=>p.join(' ')).join(' L')+(line.length===1?' l.1 0':''))
    path.setAttribute('stroke','#172e37');path.setAttribute('stroke-width',b.widths[i]);path.setAttribute('stroke-linecap','round');path.setAttribute('fill','none')
    svg.append(path)
  })
  svg.setAttribute('viewBox',[x-10,y-10,r-x+20,d-y+20].join(' '));svg.style.maxWidth=Math.max(50,(r-x+20)*.65)+'px';svg.style.margin='auto';return svg
}
async function editBlock(j,i){
  if(has(doc.questions[j].draft)&&!await promptBox('打开这条内容？','本题未加入的草稿会被替换。','打开'))return
  let dest=doc.questions[j];dest.draft=clone(dest.blocks[i]);dest.edit=i;switchQ(j)
}
function blockButtons(row,j,i){
  const group=elem('span','','actions')
  for(const [label,title,delta] of [['↑','上移',-1],['↓','下移',1],['修改','修改',0],['×','删除',2]]){
    let btn=elem('button',label);let dest=doc.questions[j];btn.title=title
    btn.dataset.change=delta;btn.disabled=delta===-1&&!i||delta===1&&i===dest.blocks.length-1
    btn.onclick=async e=>{
      e.stopPropagation()
      if(!delta)return editBlock(j,i)
      if(dest.edit!==-1)return toast('请先完成或取消该题的修改')
      if(delta===2){if(await promptBox('删除这条内容？','包括这条内容的原始笔迹。','删除'))dest.blocks.splice(i,1)}
      else dest.blocks.splice(i+delta,0,...dest.blocks.splice(i,1))
      refresh()
    }
    group.append(btn)
  }
  row.append(group)
}
function refresh(){
  let paper=$('paper'),list=$('list'),m=doc.meta
  list.replaceChildren();paper.replaceChildren(elem('h1',m.title||'数学作业'),elem('div',[m.course,m.name,m.number,m.date].filter(Boolean).join('   ·   '),'meta'))
  $('count').textContent=doc.questions.length+' 题 · '+count()+' 条'
  doc.questions.forEach((item,j)=>{
    let nav=elem('button','',j===doc.index?'active':'')
    nav.dataset.question=j;nav.append(elem('span',item.title),elem('small',(has(item.draft)?'●  ':'')+item.blocks.length))
    nav.onclick=()=>switchQ(j);list.append(nav)
    let h=elem('h3',item.title);h.dataset.question=j;h.id='q'+j;paper.append(h)
    if(!item.blocks.length)paper.append(elem('div','校对后点「加入作业」\n公式、说明和插图会按顺序排在这里。','empty'))
    item.blocks.forEach((b,i)=>{
      let row=elem('div','','block'+(item.edit===i?' editing':''));row.id='b'+j+'_'+i;row.title='点按修改，保留原始笔迹'
      if(b.type==='math'){let target=elem('div','','formula');try{renderMath(target,b.text)}catch{target.textContent=b.text}row.append(target)}
      else if(b.type==='text')row.append(elem('div',b.text))
      else row.append(drawFigure(b))
      blockButtons(row,j,i);row.onclick=()=>{if(!window.getSelection().toString())editBlock(j,i)};paper.append(row)
    })
  })
  boardQuestion();$('deleteQ').disabled=doc.questions.length===1
  save()
}
$('focus').onclick=()=>document.querySelector('main').classList.toggle('wide')
for(let key of fields)$(key).oninput=()=>{doc.meta[key]=$(key).value;refresh()}
$('qname').oninput=e=>{q().title=e.target.value||'第 '+(doc.index+1)+' 题';e.target.style.width=Math.max(5,q().title.length+1)+'em';refresh()}
$('qname').onblur=()=>{$('qname').value=q().title}
$('addQ').onclick=()=>{let n=doc.questions.length+1;while(doc.questions.some(x=>x.title==='第 '+n+' 题'))n++;doc.questions.push(question(n));switchQ(doc.questions.length-1);$('list').scrollTop=$('list').scrollHeight}
async function deleteQuestion(j){
  const item=doc.questions[j]
  if(doc.questions.length<2||!await promptBox('删除「'+item.title+'」？','本题的所有笔迹和内容将一起删除。','删除'))return
  doc.questions.splice(j,1)
  if(j===doc.index)switchQ(Math.max(0,j-1))
  else{
    if(j<doc.index)doc.index--
    refresh()
  }
}
$('deleteQ').onclick=()=>deleteQuestion(doc.index)
function sample(){
  let s=fresh();s.meta.title='导数与切线';s.meta.course='高等数学 · 示例'
  const block=(type,text)=>({...emptyBlock(type),text})
  s.questions[0].blocks=[block('text','用定义求平方函数在任意一点的导数。'),block('math',"f'(x)=\\lim_{h\\to 0}\\frac{(x+h)^2-x^2}{h}\n=\\lim_{h\\to 0}(2x+h)\n=2x"),block('text','当横坐标为 1 时，切线的斜率为 2。')]
  let g=emptyBlock('figure')
  g.paths=[[[56,355],[578,355],[559,346]],[[305,416],[305,32],[296,52]],Array.from({length:201},(_,i)=>[105+2*i,355-(i-100)**2*.028]),[[271,473],[492,164]],[[405,285],[405,355]]]
  g.widths=[3,3,5,4,2]
  s.questions.push({...question(2),blocks:[block('text','写出曲线在该点处的切线方程，并画出示意图。'),block('math','y-1=2(x-1)\ny=2x-1'),g]})
  return s
}
function validate(s){
  const validB=b=>b&&['math','text','figure'].includes(b.type)&&typeof b.text==='string'&&b.text.length<80000&&Array.isArray(b.paths)&&Array.isArray(b.widths)&&b.widths.length===b.paths.length&&b.paths.every((path,i)=>Number.isFinite(b.widths[i])&&b.widths[i]>0&&b.widths[i]<=20&&Array.isArray(path)&&path.length&&path.every(p=>Array.isArray(p)&&p.length===2&&p.every((v,j)=>Number.isFinite(v)&&v>=0&&v<=(j?480:960))))
  if(s?.version!==1||!fields.every(k=>typeof s.meta[k]==='string')||!Array.isArray(s.questions)||!Number.isInteger(s.index)||!s.questions[s.index]||!s.questions.every(x=>typeof x.title==='string'&&Array.isArray(x.blocks)&&x.blocks.every(validB)&&validB(x.draft)&&Number.isInteger(x.edit)&&x.edit>=-1&&x.edit<x.blocks.length))throw Error('请选择 InkTeX 保存的 JSON 作业副本')
  return s
}
function load(s){doc=validate(s);for(let k of fields)$(k).value=doc.meta[k];switchQ(doc.index)}
async function replace(action){
  try{
    let s
    if(action==='open'||action==='history'){let str=action==='history'?await host('history',{kind:'draft'}):await host('load');if(!str)return;s=validate(JSON.parse(str))}
    if((!ready||action==='history'||count()||doc.questions.some(d=>has(d.draft))||fields.some(k=>doc.meta[k]!==fresh().meta[k]))&&!await promptBox('替换本机草稿？','当前内容会被替换。如果要保留，请先取消并点「保存副本」。','替换'))return
    const next=s||(action==='new'?fresh():sample())
    await host('save',{text:serializeDoc(next),checkpoint:true})
    ready=true
    load(next)
    if(onBoard())boardMode(false)
  }catch(e){failure(e)}
}
window.recoverInk=kind=>{
  if(active!==null||exporting||$('dialog').open||scratchPad.drawing)return
  if(kind==='scratch')return scratchPad.recover()
  if(scratchPad.open)return toast('请先退出草稿本，再恢复作业')
  return replace('history')
}
for(let action of ['new','sample','open'])$(action).onclick=()=>replace(action)
let exporting=false
async function exportFile(format){
  if(exporting)return
  if(format!=='json'){
    const j=doc.questions.findIndex(x=>has(x.draft)||x.edit>=0)
    if(j>=0){switchQ(j);return toast(q().title+' 有未加入的内容，请先确认或放弃')}
    if(!count())return toast('先加入一条公式、说明或插图')
  }
  exporting=true
  try{
    let content=clone(doc)
    if(format!=='json'){
      content.questions.forEach(item=>{item.blocks.forEach(b=>{if(b.type==='math')b.body=alignMath(b.text)})})
      content={format,doc:content}
    }
    $(format==='json'?'save':format).disabled=true
    const result=await host('export',{format,name:doc.meta.title||'数学作业',text:format==='json'?serializeDoc(content):JSON.stringify(content)})
    if(result)toast('已保存 '+result)
  }catch(e){failure(e)}
  finally{$(format==='json'?'save':format).disabled=false;exporting=false}
}
$('save').onclick=()=>exportFile('json');$('tex').onclick=()=>exportFile('tex');$('pdf').onclick=()=>exportFile('pdf')
$('help').onclick=()=>promptBox('用数位板写作业','按 ⌘B 切换大黑板和作业视图。黑板右上角可切换深浅底色和全屏。识别结果显示在右下角。拖动标题栏移动，拖左上角缩放，双击公式放大。按 ⇧⌘C 复制 LaTeX，右键可复制带定界符的公式。预览区支持按住笔拖动翻阅，按住 Option 可选中文字。\n\n可连续写多行推导，行间稍留空隙，停笔识别后按 ⌘↵ 一起加入。矩阵、分段函数可取消「自动分行」再识别。拖动画笔旁滑块调整新笔迹粗细。手动修改过的内容不会被自动识别覆盖。\n\nP 画笔，E 擦除整笔，R 识别当前笔迹，⌘Z 撤销笔迹。按 M6 最右下键或 ⌘/ 查看中文键位。右键点击画布、题目或作业内容可查看更多操作。预览区点按任意一条可以修改或移动。每道题会保留未加入的草稿，空题不导出。\n\n中文可键入或用本机文字识别。插图保留原线条。当前作业自动存到本机，换作业前请用 ⌘S 保存含笔迹的 JSON 副本。PDF 由内置 KaTeX 和 WebKit 离线排版。\n\n公式模型 Screen2TeX 104M · Wei Zhuo（CC BY-NC-SA 4.0），仅供非商业用途。','知道了','')
window.command=k=>{
  if(k==='/')return showKeys()
  closeActions()
  if($('dialog').open)return
  if(k==='d')return scratchPad.toggle()
  if(scratchPad.open)return scratchPad.command(k)
  ;({b:onBoard()?$('boardBack'):$('boardOpen'),n:$('new'),o:$('open'),s:$('save'),p:$('pdf')})[k]?.click()}
document.addEventListener('keydown',e=>{
  if(window.scratchPad?.open||$('dialog').open||e.isComposing||e.defaultPrevented||active!==null)return
  if(e.metaKey&&e.key==='Enter'){e.preventDefault();$('commit').click();return}
  if(e.metaKey&&e.shiftKey&&e.key.toLowerCase()==='n'){e.preventDefault();$('addQ').click();return}
  if(['TEXTAREA','INPUT'].includes(e.target.tagName))return
  if(e.metaKey&&e.key.toLowerCase()==='z'){e.preventDefault();$(e.shiftKey?'redo':'undo').click()}

})
setWidth(1.9)
async function start(){
  try{setWidth(Number(await host('penGet')))}catch{}
  try{let data=await host('restore');load(data?JSON.parse(data):fresh());ready=true;$('status').textContent=data?'已恢复草稿':'自动保存到本机'}
  catch(e){
    if(window.inkHost){
      try{
        const raw=await host('backup')
        let backup
        try{backup=validate(JSON.parse(raw))}catch{}
        load(backup||fresh());ready=true
        $('status').textContent=backup?'已恢复上次备份':'已打开空白作业'
        failure(Error('当前作业读取失败。'+(backup?'已恢复上一次备份，请保存副本。':'已打开空白作业，可点「快照」选择历史版本。')+
          '\n如有损坏的原文件，已留在 %LOCALAPPDATA%\\InkSuite\\Recovery 目录。'))
        return
      }catch{}
    }
    load(fresh());$('status').textContent='自动保存未启用';failure(window.inkHost?e:'无法打开原作业，已保留文件。请用「文件 → 恢复作业快照」或打开有效的作业副本。')
  }
}
