'use strict'
;(()=>{
  const pref={touch:true,pressure:false,preferX:true}
  const loaded=window.inkHost('preferences').then(data=>Object.assign(pref,data)).catch(()=>{})
  window.inkPen={
    ignore:e=>!pref.touch&&e.pointerType==='touch',
    weight(e,width){
      if(!pref.pressure||e.pointerType!=='pen')return null
      // One width per stroke preserves the common Mac/Windows, TikZ and PDF formats.
      let sum=0,n=0
      return p=>{
        if(p.pressure>0&&p.pressure<=1){sum+=p.pressure;n++}
        return Math.round(width*(n ? .45+1.1*sum/n : 1)*100)/100
      }
    }
  }
  window.flushInk=()=>({draft:ready?serializeDoc(doc):'',scratch:scratchPad.serialize()})
  const namedKeys=new Set(['F10','F13','F14','F15','F16','F17','F18','F20'])
  let composing=false
  document.addEventListener('compositionstart',()=>{composing=true},true)
  document.addEventListener('compositionend',()=>{composing=false},true)
  window.addEventListener('blur',()=>{composing=false})
  document.addEventListener('keydown',e=>{
    if(composing||e.isComposing||e.keyCode===229||e.altKey||e.metaKey||e.defaultPrevented)return
    if($('winHistory')?.open){e.stopImmediatePropagation();return}
    if($('winSettings')?.open){
      if(!['Tab','Escape'].includes(e.key)&&!(e.key==='Enter'&&!e.ctrlKey&&!e.shiftKey)){
        const label=/^[a-z]$/i.test(e.key)?e.key.toUpperCase():e.key
        if(!e.repeat&&!['Control','Shift'].includes(e.key))
          $('keyProbe').textContent='按键　'+[e.ctrlKey?'Ctrl':'',e.shiftKey?'Shift':'',label].filter(Boolean).join('+')
        if(e.key!==' ')e.preventDefault()
      }
      e.stopImmediatePropagation()
      return
    }
    const stop=()=>{e.preventDefault();e.stopImmediatePropagation()}
    if(!e.ctrlKey&&!e.shiftKey&&namedKeys.has(e.key)){
      stop()
      if(!e.repeat)window.tabletKey(e.key)
      return
    }
    if(!ready||active!==null||window.scratchPad?.drawing||exporting||$('dialog').open)return
    if(e.key==='F11'){stop();if(!e.repeat)host('fullscreen').catch(failure);return}
    if(!e.ctrlKey)return
    const field=e.target.closest?.('input:not([type=range]):not([type=checkbox]),textarea,[contenteditable=true]')
    const which=e.key.toLowerCase()
    let action
    if(e.shiftKey&&e.code==='KeyH')action=()=>$('historyButton').click()
    else if(e.shiftKey&&e.code==='KeyN')action=()=>window.tabletKey('F16')
    else if(e.shiftKey&&e.code==='KeyC')action=()=>scratchPad.open?$('sCopy').click():onBoard()?livePanel.copy('latex'):$('copy').click()
    else if(!field&&(which==='z'||which==='y'))action=()=>window.tabletKey(which==='y'||e.shiftKey?'F14':'F13')
    else if(e.key==='Enter')action=()=>window.tabletKey('F15')
    else if(which==='j')action=()=>host('tutor').catch(failure)
    else if(which==='k')action=()=>window.tabletKey('F18')
    else if(['n','s','o','p','b','d','=','+','-','0','/'].includes(which))action=()=>window.command(which)
    else if(e.code==='Slash')action=()=>window.command('/')
    if(!action)return
    stop()
    if(!e.repeat||['=','+','-'].includes(which))action()
  },true)

  document.addEventListener('DOMContentLoaded',async()=>{
    await loaded
    const panel=document.createElement('dialog')
    panel.id='winSettings'
    panel.setAttribute('aria-labelledby','penTitle')
    panel.innerHTML='<div class="winTitle"><h2 id="penTitle">数位笔与识别</h2><span class="grow"></span><button id="winClose" aria-label="关闭">×</button></div>'+
      '<div class="winReadout"><span id="deviceProbe">在下面试写几笔</span><span class="grow"></span><span id="keyProbe">按下板键查看键值</span></div>'+
      '<canvas id="penProbe" width="1000" height="226" aria-label="试写区，不保存笔迹"></canvas>'+
      '<div class="winReadout"><span id="pressureProbe">等待输入</span><meter min="0" max="1" value="0" aria-label="笔压"></meter><span class="grow"></span><button id="winClear">清除试写</button></div>'+
      '<label><input type="checkbox" id="pressure">按每笔平均压力调整粗细</label>'+
      '<label><input type="checkbox" id="touch">允许手指书写</label>'+
      '<label><input type="checkbox" id="preferX">识别公式时优先小写 x（x / χ）</label>'+
      '<p>驱动支持 Windows Ink 时，建议为 InkTeX.exe 启用。鼠标模式可书写，无压感。关闭手指书写可减少掌缘误触。</p>'+
      '<div class="row"><small id="winVersion"></small><span class="grow"></span><button id="winGuide" class="line">指南 F1</button><button id="winKeys" class="line">板键示例</button><button id="winDone" class="primary">完成</button></div>'
    document.body.append(panel)
    $('winVersion').textContent='InkSuite '+(pref.version||'')+' · x64'
    for(const key of ['pressure','touch','preferX']){
      const box=$(key)
      box.checked=pref[key]
      box.onchange=async()=>{
        try{await host('preference',{key,enabled:box.checked});pref[key]=box.checked}
        catch(err){box.checked=pref[key];$('keyProbe').textContent=err.message}
      }
    }
    const demo=$('penProbe'),c=demo.getContext('2d')
    let id=null,last=null,maximum=0
    function clear(){
      c.clearRect(0,0,demo.width,demo.height)
      maximum=0;panel.querySelector('meter').value=0
      $('pressureProbe').textContent='等待输入'
      $('deviceProbe').textContent='在下面试写几笔'
      $('keyProbe').textContent='按下板键查看键值'
    }
    function paint(e) {
      const rect=demo.getBoundingClientRect()
      const p=[(e.clientX-rect.left)*demo.width/rect.width,(e.clientY-rect.top)*demo.height/rect.height]
      const pen=e.pointerType==='pen',pressure=pen?Math.max(0,Math.min(1,e.pressure)):0
      maximum=Math.max(maximum,pressure)
      $('deviceProbe').textContent=pen?(e.buttons&32?'Windows Ink · 橡皮':'Windows Ink · 数位笔'):e.pointerType==='touch'?'触摸':'鼠标 / 兼容模式'
      $('pressureProbe').textContent=pen?'笔压 '+Math.round(pressure*100)+'%　峰值 '+Math.round(maximum*100)+'%':'无笔压数据'
      panel.querySelector('meter').value=pressure
      c.strokeStyle='#defbe9';c.lineCap='round';c.lineWidth=pen?2+pressure*9:4
      c.beginPath();c.moveTo(...(last||[p[0]-.1,p[1]]));c.lineTo(...p);c.stroke()
      last=p
    }
    demo.onpointerdown=e=>{
      if(id!==null)return
      e.preventDefault();id=e.pointerId;last=null;demo.setPointerCapture(id);paint(e)
    }
    demo.onpointermove=e=>{if(e.pointerId===id)paint(e)}
    demo.onlostpointercapture=demo.onpointerup=demo.onpointercancel=e=>{if(id===e.pointerId)id=null}
    demo.oncontextmenu=e=>e.preventDefault()
    $('winClear').onclick=clear
    $('winDone').onclick=$('winClose').onclick=()=>panel.close()
    $('winGuide').onclick=window.openInkGuide
    $('winKeys').onclick=()=>{panel.close();showKeys()}
    panel.onclose=clear
    for(const name of ['paperKeys','boardKeys','sKeys']){
      const button=$(name)
      button.textContent='数位笔'
      button.title='试写、笔压和识别设置 · F10 查看板键示例'
      button.onclick=()=>{if(active===null&&!scratchPad.drawing&&!exporting)panel.showModal()}
    }
    const help=$('help')
    help.title='图文使用指南　F1'
    help.setAttribute('aria-label',help.title)
    help.onclick=window.openInkGuide
    const tutor=elem('button','辅导','line')
    tutor.id='paperTutor';tutor.title='打开 InkTutor　Ctrl+J'
    tutor.onclick=()=>host('tutor').catch(failure)
    help.before(tutor)
    const history=elem('button','快照','line')
    history.id='historyButton'
    history.title='恢复作业或草稿本快照　Ctrl+Shift+H'
    const snapshots=document.createElement('dialog')
    snapshots.id='winHistory'
    snapshots.setAttribute('aria-labelledby','archiveTitle')
    snapshots.innerHTML='<h2 id="archiveTitle">恢复历史快照</h2>'+
      '<p>作业和草稿本各保留最近 12 份快照。选择 JSON 文件并确认后，才会替换当前内容。</p>'+
      '<div class="row"><button id="historyCancel">取消</button><span class="grow"></span>'+
      '<button class="line" id="historyDraft">恢复作业</button><button class="primary" id="historyScratch">恢复草稿本</button></div>'
    document.body.append(snapshots)
    history.onclick=()=>{
      if(active!==null||scratchPad.drawing||exporting||$('dialog').open)return
      $('historyDraft').disabled=scratchPad.open
      snapshots.showModal()
    }
    $('historyCancel').onclick=()=>snapshots.close()
    $('historyDraft').onclick=()=>{snapshots.close();window.recoverInk('draft')}
    $('historyScratch').onclick=()=>{snapshots.close();window.recoverInk('scratch')}
    $('sample').before(history)
  })
})()
