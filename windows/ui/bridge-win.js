'use strict'
;(() => {
  let serial=0
  const waiting=new Map()
  window.inkHost=(op,data={})=>new Promise((resolve,reject)=>{
    const id=++serial
    waiting.set(id,{resolve,reject})
    window.chrome.webview.postMessage({...data,id,op})
  })
  window.openInkGuide=()=>window.inkHost('guide').catch(err=>{
    const target=document.querySelector('#winSettings[open] #keyProbe,#settings[open] #configStatus')
    if(target)target.textContent=err.message
    else if(window.inkUpdate)window.inkUpdate({feedback:err.message})
    else window.toast?.(err.message)
  })
  document.addEventListener('keydown',e=>{
    if(e.key!=='F1'||e.ctrlKey||e.shiftKey||e.altKey||e.metaKey||e.isComposing)return
    e.preventDefault();e.stopImmediatePropagation()
    if(!e.repeat)window.openInkGuide()
  },true)
  window.chrome.webview.addEventListener('message',({data})=>{
    const request=waiting.get(data.id)
    if(!request){
      if(data.toast)window.toast?.(data.toast)
      if(data.update)window.inkUpdate?.(data.update)
      return
    }
    waiting.delete(data.id)
    if(data.error)request.reject(Error(data.error))
    else request.resolve(data.result)
  })
})()
