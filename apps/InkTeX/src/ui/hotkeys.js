'use strict'
function mapKey(event,editing){
  if(event.repeat||event.isComposing||event.ctrlKey||event.metaKey||event.shiftKey||event.altKey)return null
  const f={F13:'undo',F14:'redo',F15:'commit',F16:'add',F17:'toggle',F18:'correct',F20:'save'}
  for(const k of [event.key,event.code])if(Object.hasOwn(f,k))return f[k]
  if(editing)return null
  const code=event.code||'Key'+String(event.key).toUpperCase()
  return ({KeyP:'pen',KeyE:'eraser',KeyR:'recognize'})[code]||null
}
if(typeof module!=='undefined')module.exports=mapKey
