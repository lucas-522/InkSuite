'use strict'
const $=id=>document.getElementById(id)
let state={},items=[],index=0
const say=msg=>{$('feedback').textContent=msg}
const names={local:'仅本机',api:'OpenAI API',subscription:'ChatGPT',deepseek:'DeepSeek API',gemini:'Gemini API',
  agy:'Antigravity 直连',desktop:'Gemini Desktop',antigravity:'Antigravity MCP',mcp:'Qoder / MCP'}
const costs={subscription:'使用 ChatGPT 账号的 Codex 额度。',agy:'使用 Google CLI 账号额度，本次会话关闭额外 AI 积分。',
  api:'OpenAI API 单独计费。',deepseek:'DeepSeek API 单独计费。',gemini:'Gemini API 单独计费。'}
const policies={
  economy:'节省模式停笔 10 秒，间隔 8 分钟，每小时最多 8 次。',
  balanced:'均衡模式停笔 8 秒，短笔画多等 4 秒。通常间隔 3 分钟，纠错后 45 秒，连续静默最长 10 分钟。每小时最多 15 次。',
  practice:'陪练模式停笔 5 秒，间隔 1 分钟，每小时最多 30 次。'
}
const drafts=new Map()
const general=()=>state.route?.target==='standard'
const call=(op,data={})=>inkHost(op,{epoch:state.route?.epoch,...data})
let asking=false
function render(){
  const entry=items[index]
  $('prev').disabled=!index
  $('next').disabled=index>=items.length-1
  $('count').textContent=entry?(index+1)+' / '+items.length:''
  $('title').textContent=entry?entry.title:'数学助教'
  $('rating').hidden=!entry||!state.canVote||index!==items.length-1
  const box=document.querySelector('main')
  box.replaceChildren()
  if(!entry){
    const r=state.route
    box.textContent=!r||r.blocked?'对话连接暂不可用。请检查本机登记与当前对话状态。':
      !r.target?'点「选择对话」决定把问题交给谁。各对话的提问记录和题库彼此独立。':
      !general()?r.bound?'当前对话已接入。可输入问题，或打开草稿本点「看一眼」。':'问题和笔迹会暂存于所选对话。请在对应的助手中接入辅导。':
      state.mode==='local'?'当前使用本机队列，需要本地辅导程序接收请求。\n\n也可以在「AI 设置」选择联网辅导。':
      state.mode==='desktop'?'输入问题或点「看一眼」，预览后自行交给 Gemini 桌面应用。请在 Gemini 查看回复。':
      '输入一道题，或打开草稿本写几步，再点「看一眼」。可在「辅导设置」中选择要附带的题目。'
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


function controls(){
  const r=state.route,blocked=!r?.target||r.blocked
  const occupied=state.busy||state.capturing||state.loggingIn||state.queued
  const locked=blocked||state.queued||state.capturing||state.loggingIn
  $('ask').disabled=!!(locked||asking)
  $('look').disabled=!!locked
  $('setup').disabled=!!(occupied||!general())
  $('study').disabled=!!(blocked||occupied)
  $('route').disabled=!!(r?.bound||r?.blocked||occupied)
  $('question').disabled=blocked
  $('auto').disabled=!!(blocked||(!state.automatic&&(occupied||(!general()&&!r.allowsAuto)||state.mode==='desktop')))
  $('auto').textContent=state.automatic?'停止 · 余 '+state.remaining:'自动点评'
  $('auto').setAttribute('aria-pressed',state.automatic)
  $('auto').title=policies[state.policy]||''
  $('backup').hidden=!state.backupAvailable||!general()
  $('accept').disabled=$('dismiss').disabled=!!occupied
  $('rating').hidden=!items.length||!state.canVote||index!==items.length-1
  for(const key of ['apply','login','check','checkAgy','choice','copyMcp'])$(key).disabled=!!occupied
}
window.inkUpdate=update=>{
  if(update.state){
    const old=state.route,r=update.state.route
    if(update.reset||old&&old.epoch!==r.epoch){
      if(old?.target)drafts.set(old.target,$('question').value)
      const field=$('question')
      // A new input node drops the browser's cross-conversation undo stack.
      const fresh=field.cloneNode(false)
      fresh.value=drafts.get(r.target)||''
      field.replaceWith(fresh);wireQuestion()
      for(const modal of document.querySelectorAll('dialog[open]'))modal.close()
      items=[];index=0;asking=false;say('')
    }
    state=update.state
    $('route').hidden=!r.enabled
    $('route').textContent=r.blocked?'接入暂停':r.title
    $('mode').textContent=general()?(names[state.mode]||'请选择接入方式')+(state.mode==='local'?(state.online?' · 在线':' · 等待接入'):state.needsPair?' · 待配对':''):
      (r.target?(r.bound?(r.allowsAuto?'已接入':'已接入 · 仅手动'):'本机暂存'):'')
    $('attached').hidden=!state.attached
    $('attached').textContent='已附题 · '+state.attached
    $('attached').title=state.attached
    $('pin').setAttribute('aria-pressed',state.pinned)
    controls()
    if(state.busy)say(state.queued?'已排队，上一条完成后再发送。':'正在处理…')
    else if(['正在处理…','已排队，上一条完成后再发送。'].includes($('feedback').textContent))say('')
    if(!items.length)render()
  }
  if(update.history!==undefined){
    try{
      const list=update.history?JSON.parse(update.history).items:[]
      items=list.filter(item=>typeof item?.body==='string'&&typeof item.title==='string').slice(-24)
      index=Math.max(0,items.length-1);render()
    }catch{items=[];index=0;render();say('无法读取本机历史记录。')}
  }
  if(update.feedback)say(update.feedback)
}
async function cmd(op,data){
  const ticket=state.route?.epoch
  try{
    const msg=await call(op,data)
    if(ticket!==state.route?.epoch)return false
    if(msg)say(msg)
    return true
  }catch(e){if(ticket===state.route?.epoch)say(e.message);return false}
}
$('prev').onclick=()=>{if(index>0){index--;render()}}
$('next').onclick=()=>{if(index<items.length-1){index++;render()}}
$('pin').onclick=()=>cmd('pin')
$('scratch').onclick=()=>cmd('scratch')
$('look').onclick=()=>cmd('look')
$('accept').onclick=()=>cmd('vote',{accepted:true})
$('dismiss').onclick=()=>cmd('vote',{accepted:false})
$('ask').onclick=async()=>{
  const field=$('question'),text=field.value
  if(!text.trim()){say('请输入要问的问题。');field.focus();return}
  asking=true;controls()
  try{if(await cmd('ask',{text})&&field.value===text)field.value=''}
  finally{if(field===$('question')){asking=false;controls()}}
}
function wireQuestion(){
  $('question').onkeydown=e=>{
    if(e.key==='Enter'&&!e.shiftKey&&!e.isComposing&&e.keyCode!==229){
      e.preventDefault();if(!e.repeat)$('ask').click()
    }
  }
}
wireQuestion()
function choose(){
  const mode=$('choice').value,service=state.services[mode],paired=['mcp','antigravity'].includes(mode)
  $('api').hidden=!service
  $('subscription').hidden=mode!=='subscription'
  $('mcp').hidden=!paired
  $('agy').hidden=mode!=='agy'
  $('key').value=$('pairing').value=''
  $('model').value=service?.model||''
  $('keyLabel').textContent=names[mode]+' 密钥'
  $('key').placeholder=service?.saved?'留空沿用此服务的密钥':'输入此服务的 API Key'
  $('removeLabel').hidden=!service?.saved
  $('remove').checked=false
  $('key').disabled=$('model').disabled=false
  $('pairing').placeholder=mode===state.mode&&!state.needsPair?'留空沿用本次连接':'10 位连接码，重启后需重新配对'
  $('explain').textContent=service?'只向 '+names[mode]+' 发送本次问题或笔迹，按用量单独计费。密钥由当前 Windows 用户加密保存。':
    paired?'复制配置到可信客户端。让目标对话调用 ink_pair，填入连接码后保存，再让助手用 ink_next 收取问题。对方可能使用云端模型和额度。':
    {local:'把手动提问和看图请求放进本机队列，等待你自己的辅导程序接收。不会调用联网模型。',
     agy:'需另装并登录 Google Antigravity CLI。可在此直接收发问题和笔迹，支持自动点评。'+costs.agy,
     subscription:'使用内置 Codex CLI 和本机默认的 ChatGPT 登录。'+costs.subscription+' 只发送本次问题或当前视口的笔迹，可另选附题。',
     desktop:'手动复制问题或图片，或另存为附件，再交给 Gemini 桌面应用。不会自动发送、附题或读取回复。'}[mode]
  $('configStatus').textContent=''
}
$('remove').onchange=()=>{
  $('key').disabled=$('model').disabled=$('remove').checked
  $('key').value=''
}
$('choice').onchange=()=>{
  choose()
  if($('choice').value==='subscription')$('check').click()
}
async function settings(preselect){
  if(!await cmd('settings'))return
  $('choice').value=preselect||state.mode
  $('later').textContent=state.configured?'取消':'稍后设置'
  $('choice').onchange();$('settings').showModal()
}
$('guide').onclick=window.openInkGuide
$('setup').onclick=()=>settings()
$('backup').onclick=()=>settings('agy')
$('settings').onclose=()=>{$('key').value=$('pairing').value=''}
$('later').onclick=()=>$('settings').close()
$('apply').onclick=async()=>{
  const mode=$('choice').value
  try{
    $('apply').disabled=true
    $('configStatus').textContent=mode==='agy'?'正在验证 Google CLI 签名…':'正在保存…'
    await call('configure',{mode,key:$('key').value,model:$('model').value,remove:$('remove').checked,removeMode:mode,pairing:$('pairing').value})
    $('settings').close()
  }catch(e){$('configStatus').textContent=e.message}
  finally{controls()}
}
for(const name of ['login','check','checkAgy','copyMcp'])$(name).onclick=async()=>{
  const selected=$('choice').value
  $('configStatus').textContent=name==='login'?'请在浏览器中完成登录。':'正在检查…'
  try{
    const message=await call(name==='checkAgy'||name==='copyMcp'?name:'login',{launch:name==='login',mode:selected})
    if(selected===$('choice').value)$('configStatus').textContent=message
  }catch(e){$('configStatus').textContent=e.message}
}
$('auto').onclick=()=>{
  if(state.automatic)return cmd('stop')
  if(general()&&(state.mode==='local'||state.needsPair))return settings()
  if(!state.scratch)return say('请先打开草稿本。')
  $('cost').textContent=(general()?'将当前视口的笔迹发送给 '+names[state.mode]+'。'+(costs[state.mode]||'外部助手可能调用云端服务。'):
    '只将本轮新增的可见笔迹交给「'+state.route.title+'」。')+(state.attached?' 会附上所选题目和进展。':'')
  $('rule').textContent=policies[state.policy]+' 最近一小时还可尝试 '+state.remaining+' 次。'
  $('consent').showModal()
}
$('yes').onclick=()=>{$('consent').close();cmd('start',{confirmed:true})}
$('no').onclick=()=>$('consent').close()


let study,lesson
function emptyLesson(){
  return {id:crypto.randomUUID(),title:'',problem:'',goal:'',constraints:'',style:study.styles[0],steps:[]}
}
function captureLesson(){
  if(!lesson)return
  lesson.title=$('lessonTitle').value.trim()
  for(const key of ['problem','goal','constraints','style'])lesson[key]=$(key).value
  if(!study.lessons.includes(lesson)&&[lesson.title,lesson.problem,lesson.goal,lesson.constraints].some(x=>x.trim()))
    study.lessons.push(lesson)
}
function switchLesson(id){
  lesson=study.lessons.find(it=>it.id===id)||emptyLesson()
  $('lessons').replaceChildren(new Option('＋ 新题目',''),...study.lessons.map((it,i)=>new Option((i+1)+'　'+(it.title||'未命名题目'),it.id)))
  $('lessons').value=study.lessons.includes(lesson)?lesson.id:''
  $('removeLesson').disabled=!study.lessons.includes(lesson)
  $('lessonTitle').value=lesson.title
  for(const key of ['problem','goal','constraints','style'])$(key).value=lesson[key]||''
  $('steps').replaceChildren(...lesson.steps.map(text=>{const li=document.createElement('li');li.textContent=text;return li}))
  $('clearSteps').disabled=!lesson.steps.length
  $('attach').checked=false
  $('studyError').textContent=''
}
function selectTab(book){
  $('book').hidden=!book
  $('usagePanel').hidden=book
  $('lessonTab').setAttribute('aria-pressed',book)
  $('usageTab').setAttribute('aria-pressed',!book)
  document.querySelector('.studyBody').scrollTop=0
}
$('lessonTab').onclick=()=>selectTab(true)
$('usageTab').onclick=()=>selectTab(false)
function policyHint(){$('policyHint').textContent=policies[$('policy').value]}
$('policy').onchange=policyHint
$('study').onclick=async()=>{
  try{
    study=await call('study')
    if(study.epoch!==state.route.epoch)return
    const {activity:a}=study,d=a.daily
    $('studyWhere').textContent=state.route.title
    $('policy').value=a.mode;policyHint()
    $('usage').textContent=a.blocked?'用量记录无法读写，自动点评已暂停。':[
      '今日尝试　手动 '+d.manual+'　自动 '+d.automatic+'　静默 '+d.quiet+'　纠错 '+d.corrections,
      '失败 '+d.failures+'　重复 '+d.duplicate+'　采纳 '+d.accepted+'　忽略 '+d.dismissed,
      '平均耗时 '+(d.finished?(d.seconds/d.finished).toFixed(1)+' 秒':'—')+'　次数不代表实际账单'
    ].join('\n')
    $('style').replaceChildren(...study.styles.map(s=>new Option(s,s)))
    $('book').disabled=study.unavailable
    $('attach').disabled=!study.canAttach||study.unavailable
    $('attachLabel').textContent=study.canAttach?'附上所选题目、偏好与最近 5 条进展':'当前方式不附题，可先在本机保存题目'
    switchLesson(study.attached)
    $('attach').checked=!!study.attached
    if(study.unavailable)$('studyError').textContent='题库无法读取，已保留原文件。仍可调整点评模式。'
    selectTab(!study.unavailable)
    $('lessonDialog').showModal()
    document.querySelector('.studyBody').scrollTop=0
  }catch(e){say(e.message)}
}
$('lessons').onchange=()=>{
  const id=$('lessons').value
  captureLesson();switchLesson(id)
}
$('removeLesson').onclick=()=>{
  study.lessons=study.lessons.filter(it=>it!==lesson)
  switchLesson('')
  $('studyError').textContent='保存后将删除本题。点取消可放弃更改。'
}
$('clearSteps').onclick=()=>{
  lesson.steps=[];$('clearSteps').disabled=true;$('steps').replaceChildren()
  $('studyError').textContent='保存后清空本题进展，消息历史保留。'
}
$('saveStudy').onclick=async()=>{
  try{
    captureLesson()
    const bad=study.lessons.find(it=>!it.title)
    if(bad){selectTab(true);switchLesson(bad.id);$('lessonTitle').focus();throw Error('请填写题目简称。')}
    if($('attach').checked&&!lesson.title){selectTab(true);$('lessonTitle').focus();throw Error('请填写要附带的题目简称。')}
    await call('saveStudy',{epoch:study.epoch,revision:study.revision,policy:$('policy').value,
      lessons:JSON.stringify(study.lessons),attached:$('attach').checked?lesson.id:''})
    $('lessonDialog').close()
  }catch(e){$('studyError').textContent=e.message}
}
$('cancelStudy').onclick=()=>$('lessonDialog').close()
$('lessonDialog').onclose=()=>{study=lesson=null;$('steps').replaceChildren()}
$('route').onclick=()=>{
  $('routeList').replaceChildren(...state.route.profiles.map(p=>new Option(p.title+' · 本机暂存',p.key)),new Option('通用辅导 · AI 与本机助手','standard'))
  if(state.route.target)$('routeList').value=state.route.target
  $('routeList').onchange()
  $('routes').showModal()
}
$('routeList').onchange=()=>{
  const open=$('routeList').value==='standard'
  $('routeNote').textContent=open?'切到通用辅导后，联网查看会发送共用草稿本的可见笔迹。请先移开无关内容。':''
  $('routeOK').textContent=open?'确认切换到通用辅导':'选择'
}
$('routeCancel').onclick=()=>$('routes').close()
$('routeOK').onclick=async()=>{
  try{
    await call('selectRoute',{target:$('routeList').value,confirmed:true})
    $('routes').close()
  }catch(e){$('routeNote').textContent=e.message}
}
;(async()=>{
  window.inkUpdate({state:await inkHost('status')})
  await inkHost('ready')
  if(general()&&!state.configured)await settings()
})().catch(e=>say(e.message))
