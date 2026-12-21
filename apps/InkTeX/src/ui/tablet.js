'use strict'
;(()=>{
  let composing=false
  document.addEventListener('compositionstart',()=>{composing=true})
  document.addEventListener('compositionend',()=>{composing=false})
  function dispatch(event){
    if(!ready||active!==null||composing||event.isComposing||event.defaultPrevented||exporting)return
    if(event.key==='F10'&&!event.metaKey&&!event.ctrlKey&&!event.altKey&&!event.shiftKey){
      event.preventDefault?.()
      if(!event.repeat)showKeys()
      return
    }
    if($('dialog').open){
      if(event.key==='F15'&&!event.repeat&&!event.metaKey&&!event.ctrlKey&&!event.shiftKey&&!event.altKey){
        event.preventDefault?.()
        $('agree').click()
      }
      return
    }
    if(window.scratchPad?.open){
      // Browser events go through the scratch capture listener, including IME and text editing.
      if(!event.target)window.scratchPad.key(event)
      return
    }
    const focus=document.activeElement
    const editing=focus?.isContentEditable||['TEXTAREA','INPUT','SELECT'].includes(focus?.tagName)
    const action=mapKey(event,editing)
    if(!action)return
    event.preventDefault?.()
    window.closeActions?.()
    switch(action){
      case 'toggle':boardMode(!onBoard());break
      case 'correct':
        if(draft().type==='figure'){toast('插图按原笔迹保留');return}
        if(onBoard())correction($('correction').hidden)
        else if(focus===$('code'))focus.blur()
        else{
          document.querySelector('main').classList.remove('wide')
          $('code').focus();$('code').scrollIntoView({block:'nearest'})
        }
        break
      case 'save':$('save').click();break
      case 'add':$('addQ').click();break
      case 'recognize':
        if(draft().type==='figure')toast('插图无需识别')
        else if(working)toast('正在识别笔迹')
        else if(!draft().paths.length)toast('请先在画布上写字')
        else $('recognize').click()
        break
      case 'commit':
        if($('commit').disabled)toast(working?'正在识别笔迹':'请先写好并核对内容')
        else $('commit').click()
        break
      case 'pen':case 'eraser':case 'undo':case 'redo':
        if($(action).disabled)toast(action==='undo'?'没有可撤销的笔迹':'没有可重做的笔迹')
        else $(action).click()
        break
    }
  }
  window.tabletKey=key=>dispatch({key,code:key})
  document.addEventListener('keydown',dispatch)
})()
