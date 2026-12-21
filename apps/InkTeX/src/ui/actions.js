'use strict'
function showKeys(){
  const modal=$('dialog')
  if(modal.open){
    if(modal.classList.contains('keys'))modal.close('yes')
    return
  }
  if(active!==null||exporting||window.scratchPad?.drawing)return
  const sheet=elem('div','','keySheet')
  sheet.append(elem('div','圆环朝上，按实际位置从上往下看。','orientation'))
  const grid=elem('div','','keyGrid')
  const pairs=[
    ['撤销笔迹','F13','重做笔迹','F14'],
    ['画笔','P','整笔擦除','E'],
    ['加入或更新 · 确认','F15','新增下一题','F16'],
    ['黑板 ⇄ 作业','F17','收起或取消 · 切换预览','Esc'],
    ['打开或收起校对','F18','立即识别笔迹','R'],
    ['保存作业副本','F20','中文按键速查','F10']
  ]
  for(const [i,[a,k,b,l]] of pairs.entries()){
    const left=elem('div',a),right=elem('div',b)
    left.append(elem('kbd',k));right.prepend(elem('kbd',l))
    grid.append(left,elem('small',String(i+1)),right)
  }
  sheet.append(grid)
  if(window.scratchPad?.open){
    grid.children[14].lastChild.nodeValue='圈选识别'
    grid.children[6].firstChild.nodeValue='加入作业 · 确认'
    grid.children[8].lastChild.nodeValue='新增目标题目'
    grid.children[15].firstChild.nodeValue='保存草稿本'
    grid.children[12].firstChild.nodeValue='抓手 ⇄ 画笔'
    grid.children[9].firstChild.nodeValue='返回原页面'
    grid.children[11].lastChild.nodeValue='取消或返回'
  }
  for(const [name,desc] of window.scratchPad?.open?[
    ['H','切换抓手，用笔平移。按住空格可临时拖动，松开继续写。'],
    ['⌘0','显示所有笔迹。圆环的 ⌘= 和 ⌘- 可放大、缩小。'],
    ['R','先按识别，再围着内容画一圈，抬笔自动识别。第三排左键加入作业。']
  ]:[
    ['Esc','先取消弹窗、收起校对或还原放大的预览。平时切换预览显隐，留在黑板。'],
    ['R','长推导可关掉「停笔识别」，写完再按。已有手动校对时会先询问。'],
    ['↵','弹窗里按回车或第三排左键确认。文字输入框内 P、E、R 正常打字。']
  ]){
    const row=elem('p',desc)
    row.prepend(elem('b',name));sheet.append(row)
  }
  promptBox('M6 按键速查',sheet,'关闭','')
}
$('paperKeys').onclick=$('boardKeys').onclick=showKeys

const actionsMenu=$('actionsMenu')
function closeActions(){
  if(actionsMenu.hidden)return
  actionsMenu.hidden=true
  actionsMenu.replaceChildren()
}
function showActions(e,title,items){
  const popup=actionsMenu
  popup.setAttribute('aria-label',title)
  popup.replaceChildren(elem('div',title,'menuTitle'))
  for(const item of items){
    if(!item){popup.append(elem('hr'));continue}
    const [label,action,shortcut='',disabled=false,danger=false]=item
    const btn=elem('button',label,danger?'destructive':'')
    btn.setAttribute('role','menuitem')
    btn.tabIndex=-1
    btn.disabled=disabled
    if(shortcut)btn.append(elem('kbd',shortcut))
    btn.onclick=()=>{
      closeActions()
      if(typeof action==='string')$(action).click()
      else action()
    }
    popup.append(btn)
  }
  popup.classList.toggle('dark',(scratchPad.open||onBoard())&&!board.classList.contains('day'))
  popup.hidden=false
  popup.style.left=Math.max(8,Math.min(e.clientX,innerWidth-popup.offsetWidth-8))+'px'
  popup.style.top=Math.max(8,Math.min(e.clientY,innerHeight-popup.offsetHeight-8))+'px'
  popup.scrollTop=0
  popup.focus({preventScroll:true})
}
function menuItems(target){
  const b=draft(),math=b.type==='math',figure=b.type==='figure'
  const keys=['M6 按键速查',showKeys,'⌘/']
  const scratch=['打开草稿本',()=>scratchPad.toggle(),'⌘D']
  if(scratchPad.open)return ['草稿本',scratchPad.items(keys,target)]
  const edit=['校对内容',()=>onBoard()?correction(true):$('code').focus(),'F18']
  const commit=[q().edit===-1?'加入作业':'更新本条','commit','⌘↵',$('commit').disabled]
  const ocr=[b.text?'重新识别笔迹':'立即识别笔迹','recognize','R',$('recognize').disabled]
  const copyItems=(block,live=false)=>{
    if(block.type==='figure')return []
    const invalid=live&&$('result').classList.contains('invalid')
    const copy=format=>()=>host('copy',{text:previewCopy(block,format)}).then(()=>toast('已复制到剪贴板')).catch(failure)
    return block.type==='math'?[
      ['复制 LaTeX',copy('latex'),live&&onBoard()?'⇧⌘C':'',!block.text],
      ['复制独立公式',copy('display'),'\\[ … \\]',invalid||!block.text],
      ['复制校对框原文',copy('raw'),'',!block.text]
    ]:[['复制文字',copy('raw'),'',!block.text]]
  }
  if(target.closest('#livePreview,#result')){
    const items=[...copyItems(b,true),null,edit,ocr,commit]
    if(onBoard())items.push(null,[$('zoomPreview').title,'zoomPreview'],['恢复右下角默认大小',livePanel.reset],['收起预览','hidePreview','Esc'])
    return ['识别预览',items]
  }
  const row=target.closest('.block')
  if(row){
    const [j,i]=row.id.slice(1).split('_').map(Number)
    const item=doc.questions[j],block=item.blocks[i]
    const change=(label,n)=>{const btn=row.querySelector('[data-change="'+n+'"]')
      return [label,()=>btn.click(),'',btn.disabled||(n!==0&&item.edit!==-1),n===2]}
    return ['第 '+(i+1)+' 条',[
      change('修改本条',0),...copyItems(block),null,
      change('上移一条',-1),change('下移一条',1),
      ['在下方插入副本',()=>{item.blocks.splice(i+1,0,clone(block));refresh()},'',item.edit!==-1],
      null,change('删除本条…',2)]]
  }
  const questionTarget=target.closest('[data-question]')
  if(questionTarget){
    const j=Number(questionTarget.dataset.question),item=doc.questions[j]
    const select=()=>{if(j!==doc.index)switchQ(j)}
    return [item.title,[
      ['在黑板上书写',()=>{select();boardMode(true)}],
      ['修改题目名称',()=>{select();document.querySelector('main').classList.remove('wide');$('qname').focus();$('qname').select()}],
      ['新增下一题','addQ','F16'],
      null,['删除本题…',()=>deleteQuestion(j),'',doc.questions.length<=1,true]]]
  }
  if(target.closest('.preview')){
    return ['作业预览',[
      [document.querySelector('main').classList.contains('wide')?'还原预览':'展开预览','focus'],
      ['向上翻页','prevPage','',$('prevPage').disabled],['向下翻页','nextPage','',$('nextPage').disabled],
      null,['导出 PDF…','pdf','⌘P'],['导出 .tex…','tex'],['保存作业副本…','save','⌘S'],null,scratch,keys]]
  }
  if(target.closest('#surface,#blackboard,#tools,.pad,.dock,#editzone,#correction')){
    const items=[
      [tool==='pen'?'切换为整笔擦除':'切换为画笔',tool==='pen'?'eraser':'pen',tool==='pen'?'E':'P'],
      ['撤销笔迹','undo','⌘Z',$('undo').disabled],['重做笔迹','redo','⇧⌘Z',$('redo').disabled],
      ['清空笔迹（可撤销）','wipe','',$('wipe').disabled],null]
    if(!figure){
      items.push(ocr,[doc.auto?'关闭停笔识别':'开启停笔识别','auto'])
      if(math)items.push([$('multi').checked?'改为整块识别':'改为自动分行','multi'])
      items.push(edit)
      if(b.text)items.push(copyItems(b,true)[0])
      if(onBoard()&&b.text)items.push([$('showPreview').title,'showPreview','Esc'])
      items.push(null)
    }
    return ['书写区',[...items,commit,['新增下一题','addQ','F16'],null,scratch,keys]]
  }
  return ['InkTeX',[[onBoard()?'返回作业页':'打开大黑板',onBoard()?'boardBack':'boardOpen','⌘B'],
    ['新增下一题','addQ','F16'],['保存副本…','save','⌘S'],['导出 PDF…','pdf','⌘P'],['导出 .tex…','tex'],
    null,scratch,keys,['使用帮助','help']]]
}
document.addEventListener('contextmenu',e=>{
  if(e.target.closest('input,textarea,select,[contenteditable=true],dialog'))return
  e.preventDefault()
  if(actionsMenu.contains(e.target)||!ready||active!==null||scratchPad.drawing||$('dialog').open||exporting)return
  showActions(e,...menuItems(e.target))
})
document.addEventListener('pointerdown',e=>{if(!actionsMenu.contains(e.target))closeActions()},true)
window.addEventListener('blur',closeActions)
window.addEventListener('resize',closeActions)
document.addEventListener('keydown',e=>{
  if(e.isComposing||e.keyCode===229)return
  const stop=()=>{e.preventDefault();e.stopImmediatePropagation()}
  if($('dialog').open){
    if(e.key==='Escape'||e.key==='Enter'){
      stop()
      if(!e.repeat){
        if(e.key==='Escape'||document.activeElement===$('cancel'))$('dialog').close('no')
        else $('agree').click()
      }
    }
    return
  }
  if(actionsMenu.hidden)return
  if(e.key==='Tab'){closeActions();return}
  const buttons=[...actionsMenu.querySelectorAll('button:enabled')]
  const i=buttons.indexOf(document.activeElement),n=buttons.length
  if(['ArrowUp','ArrowDown','Home','End'].includes(e.key)){
    stop()
    if(n)buttons[e.key==='Home'?0:e.key==='End'?n-1:e.key==='ArrowDown'?(i+1)%n:i<0?n-1:(i+n-1)%n].focus()
  }else if(e.key==='Enter'||e.key===' '){
    stop()
    if(!e.repeat&&i>=0)buttons[i].click()
  }else{
    closeActions()
    if(e.key==='Escape')stop()
  }
},true)
