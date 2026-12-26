'use strict'
const $=id=>document.getElementById(id)
let state={},items=[],index=0
const say=msg=>{$('feedback').textContent=msg}
const names={local:'仅本机',api:'OpenAI API',subscription:'ChatGPT'}
function render(){
  const entry=items[index]
  $('prev').disabled=!index
  $('next').disabled=index>=items.length-1
  $('count').textContent=entry?(index+1)+' / '+items.length:''
  $('title').textContent=entry?entry.title:'数学助教'
  const box=document.querySelector('main')
  box.replaceChildren()
  if(!entry){
    box.textContent=state.mode==='local'?'当前使用本机队列。回复需要本地辅导程序。\n\n也可以在「AI 设置」选择联网辅导。':
      '输入一道题，或打开草稿本写几步，再点「看一眼」。只会发送这次问题或当前视口的笔迹。'
    return
  }
  for(const s of entry.body.split(/(\\\[[\s\S]*?\\\]|\\\([\s\S]*?\\\)|\$\$[\s\S]*?\$\$|\$[^\n$]+\$)/g)){
    const display=s.startsWith('\\[')||s.startsWith('$$')
    if(!display&&!s.startsWith('\\(')&&!s.startsWith('$')){box.append(document.createTextNode(s));continue}
    const span=document.createElement('span'),n=s[0]==='$'&&!display?1:2
    if(display)span.className='eq'
    try{katex.render(s.slice(n,-n),span,{displayMode:display,throwOnError:false,trust:false,strict:'ignore',maxExpand:300,maxSize:8})}
    catch{span.textContent=s}
    box.append(span)
  }
  box.scrollTop=0
}
window.inkUpdate=update=>{
  if(update.state){
    state=update.state
    $('mode').textContent=names[state.mode]+(state.mode==='local'?(state.online?' · 在线':' · 等待接入'):'')
    $('pin').setAttribute('aria-pressed',state.pinned)
    $('auto').textContent=state.automatic?'停止 · 余 '+state.remaining:'自动点评'
    $('auto').setAttribute('aria-pressed',state.automatic)
    $('auto').disabled=state.busy&&!state.automatic
    for(const key of ['ask','look','setup','apply','login','check'])$(key).disabled=state.busy||state.loggingIn
    if(state.busy)say('正在处理…')
    else if($('feedback').textContent==='正在处理…')say('')
    if(!items.length)render()
  }
  if(update.history!==undefined){
    try{
      const list=update.history?JSON.parse(update.history).items:[]
      items=list.filter(item=>typeof item?.body==='string'&&typeof item.title==='string').slice(-24)
      index=Math.max(0,items.length-1);render()
    }catch{say('无法读取本机历史记录。')}
  }
  if(update.feedback)say(update.feedback)
}
async function cmd(op,data){
  try{const msg=await inkHost(op,data);if(msg)say(msg);return true}
  catch(e){say(e.message);return false}
}
$('prev').onclick=()=>{if(index>0){index--;render()}}
$('next').onclick=()=>{if(index<items.length-1){index++;render()}}
$('pin').onclick=()=>cmd('pin')
$('scratch').onclick=()=>cmd('scratch')
$('look').onclick=()=>cmd('look')
$('ask').onclick=async()=>{
  const text=$('question').value
  if(await cmd('ask',{text})&&$('question').value===text)$('question').value=''
}
$('question').onkeydown=e=>{
  if(e.key==='Enter'&&!e.shiftKey&&!e.isComposing&&e.keyCode!==229){
    e.preventDefault();if(!e.repeat)$('ask').click()
  }
}
function choose(){
  const mode=$('choice').value
  $('api').hidden=mode!=='api'
  $('subscription').hidden=mode!=='subscription'
  $('explain').textContent={
    local:'问题或查看请求只写入本机队列，等待你自己的本地辅导程序。不会补发历史。',
    api:'仅发送本次问题或草稿视口的笔迹。API 按量计费。密钥由当前 Windows 用户加密保存。',
    subscription:'使用内置 Codex CLI 与本机默认 ChatGPT 登录。只发送本次问题或草稿视口的笔迹，会使用订阅额度。'
  }[mode]
  $('configStatus').textContent=''
}
$('choice').onchange=choose
async function settings(){
  await cmd('settings')
  $('choice').value=state.mode
  $('key').value=''
  $('key').placeholder=state.hasKey?'留空沿用已保存的密钥':'输入 API Key'
  $('remove').checked=false
  $('removeLabel').hidden=!state.hasKey
  $('model').value=state.model
  $('later').textContent=state.configured?'取消':'稍后设置'
  choose();$('settings').showModal()
}
$('guide').onclick=window.openInkGuide
$('setup').onclick=settings
$('settings').onclose=()=>{$('key').value=''}
$('later').onclick=()=>$('settings').close()
$('apply').onclick=async()=>{
  try{
    await inkHost('configure',{mode:$('choice').value,key:$('key').value,model:$('model').value,remove:$('remove').checked})
    $('settings').close()
  }catch(e){$('configStatus').textContent=e.message}
}
for(const name of ['login','check'])$(name).onclick=async()=>{
  $('configStatus').textContent=name==='login'?'请在浏览器中完成登录。':'正在检查…'
  try{$('configStatus').textContent=await inkHost('login',{launch:name==='login'})}
  catch(e){$('configStatus').textContent=e.message}
}
$('auto').onclick=()=>{
  if(state.automatic)return cmd('stop')
  if(state.mode==='local')return settings()
  if(!state.scratch)return say('请先打开草稿本。')
  $('cost').textContent=state.mode==='api'?'将通过 OpenAI API 发送，按量计费。':'将通过 ChatGPT 发送，使用 Codex 额度。'
  $('consent').showModal()
}
$('yes').onclick=()=>{$('consent').close();cmd('start',{confirmed:true})}
$('no').onclick=()=>$('consent').close()
;(async()=>{
  window.inkUpdate({state:await inkHost('status')})
  await inkHost('ready')
  if(!state.configured)settings()
})().catch(e=>say(e.message))
