const test=require('node:test'),assert=require('node:assert/strict')
const fs=require('node:fs'),vm=require('node:vm')
function mock(){
  const calls=[],listeners={},nodes={}
  const $=id=>nodes[id]??=({click(){calls.push(id)}})
  const c={
    document:{activeElement:{tagName:'BODY'},addEventListener:(k,f)=>listeners[k]=f},
    ready:true,active:null,working:false,exporting:false,window:{},$,
    onBoard:()=>true,correction:()=>calls.push('correct'),boardMode:()=>calls.push('toggle'),
    draft:()=>({type:'math',paths:[[[42,2]]]}),toast:m=>calls.push('toast')
  }
  vm.createContext(c)
  for(const file of ['hotkeys','tablet'])vm.runInContext(fs.readFileSync('src/ui/'+file+'.js','utf8'),c)
  return {c,calls,listeners,press:c.window.tabletKey}
}
test('native function keys and web keys invoke exactly one action each',()=>{
  const {calls,press,listeners}=mock()
  for(const key of ['F13','F14','F15','F16','F17','F18','F20'])press(key)
  for(const key of ['p','e','r'])listeners.keydown({key,code:'Key'+key.toUpperCase()})
  assert.deepEqual(calls,['undo','redo','commit','addQ','toggle','correct','save','pen','eraser','recognize'])
})
test('typing, composition, modal prompts and active strokes do not trigger shortcuts',()=>{
  const {c,calls,press,listeners}=mock()
  c.document.activeElement.tagName='TEXTAREA'
  for(const key of ['p','e','r'])listeners.keydown({key,code:'Key'+key.toUpperCase()})
  listeners.compositionstart();press('F15');listeners.compositionend()
  c.$('dialog').open=true;press('F16');c.$('dialog').open=false
  c.active=0;press('F17');c.active=null
  listeners.keydown({key:'F15',repeat:true})
  listeners.keydown({key:'F16',metaKey:true})
  assert.deepEqual(calls,[])
  press('F18');assert.deepEqual(calls,['correct'])
})
test('unready, disabled and unrelated actions leave draft alone',()=>{
  const {c,calls,press}=mock()
  c.ready=false;press('F16');c.ready=true
  press('F12');press('F19')
  c.$('commit').disabled=true;press('F15')
  assert.deepEqual(calls,['toast'])
})
