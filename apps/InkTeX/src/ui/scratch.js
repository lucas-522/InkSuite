'use strict'
const scratchPad=window.scratchPad=(()=>{
  const root=$('scratch'),pad=$('scratchCanvas'),ctx=pad.getContext('2d')
  const opened=()=>!root.hidden
  const home=()=>({x:0,y:0,k:1})
  let view=home(),strokes=[],past=[],future=[],mode='pen',size=1.9
  let recentErasures=[],lastInk=null,signal='normal'
  let action=null,space=false,loaded=false,loading=false,timer,serial=0,frame=0
  const local=e=>{const r=pad.getBoundingClientRect();return [e.clientX-r.left,e.clientY-r.top]}
  const recognition=makeScratchOCR({
    paths:()=>strokes,view:()=>view,choose:tool=>choose(tool),persist:()=>persist(),
    busy:()=>!!action,opened,repaint:()=>schedule()
  })
  function bounds(p){
    let l=Infinity,t=Infinity,r=-Infinity,b=-Infinity
    for(const [x,y] of p){l=Math.min(l,x);t=Math.min(t,y);r=Math.max(r,x);b=Math.max(b,y)}
    return [l,t,r,b]
  }
  const finite=Number.isFinite
  function decode(raw){
    const data=JSON.parse(raw),v=data.view
    if(data.version!==1||!v||![v.x,v.y,v.k].every(finite)||v.k<=0||v.k>8||!Array.isArray(data.strokes))throw Error('草稿本格式异常，已保留原文件')
    const paths=data.strokes.map(({p,w})=>{
      if(!Array.isArray(p)||!p.length||!finite(w)||w<=0||!p.every(pt=>Array.isArray(pt)&&pt.length===2&&pt.every(finite)))
        throw Error('草稿笔迹不完整，已保留原文件')
      return {p,w,box:bounds(p)}
    })
    return {paths,v,data}
  }
  function read({paths,v,data}){
    strokes=paths;view=v;viewport=data.viewport;recognition.restore(data.recognition)
    if(finite(data.size)&&data.size>=.6&&data.size<=8)size=data.size
  }
  async function recover(){
    if(action||loading||!ready||replacing)return
    try{
      const raw=await host('history',{kind:'scratch'})
      if(!raw)return
      const restored=decode(raw)
      if(!await promptBox('恢复这份草稿本？','当前草稿会先存入历史快照，撤销记录会重置。','恢复'))return
      replacing=true;root.inert=true
      clearTimeout(timer);timer=null
      await host('scratchBusy')
      await host('scratchSet',{text:raw,checkpoint:true,ink:false,restoring:true})
      recognition.reset()
      past=[];future=[];loaded=false;recentErasures=[];lastInk=null
      if(opened()){
        await host('scratchVisible',{open:true})
        read(restored);loaded=true;replacing=false
        $('sWidth').value=size;$('sWidthValue').value=size.toFixed(1)
        recognition.open();choose('pen');schedule();persist()
      }else{replacing=false;await toggle()}
      toast('已恢复草稿本快照')
    }catch(err){failure(err)}
    finally{root.inert=false;replacing=false}
  }
  let replacing=false
  let viewport, savedSerial=-1
  function serialize(){
    if(!loaded)return ''
    if(pad.clientWidth&&pad.clientHeight)viewport={width:pad.clientWidth,height:pad.clientHeight}
    return JSON.stringify({version:1,viewport,view,size,recognition:recognition.state(),strokes:strokes.map(({p,w})=>({p,w}))})
  }
  function persist(newInk=false){
    clearTimeout(timer);timer=null
    if(!loaded||action||replacing)return
    const id=++serial
    $('sStatus').textContent='保存中…'
    return host('scratchSet',{ink:newInk===true,signal,text:serialize()})
      .then(()=>{if(id===serial){savedSerial=id;$('sStatus').textContent='已存到本机'}})
      .catch(e=>{if(id===serial){$('sStatus').textContent='保存失败，请重试';toast(String(e.message||e))}})
  }
  function moved(){
    if(!timer)host('scratchBusy').catch(failure)
    schedule()
    clearTimeout(timer);timer=setTimeout(persist,220)
  }
  function paint(){
    frame=0
    if(!opened())return
    const w=pad.clientWidth,h=pad.clientHeight
    if(!w||!h)return
    const ratio=Math.min(devicePixelRatio||1,4096/w,3072/h)
    const pw=Math.round(w*ratio),ph=Math.round(h*ratio)
    if(pad.width!==pw||pad.height!==ph){pad.width=pw;pad.height=ph}
    ctx.resetTransform();ctx.clearRect(0,0,pw,ph)
    const {k,x,y}=view
    let spacing=26*k
    if(!finite(spacing)||!spacing)spacing=26
    while(spacing<16)spacing*=2
    while(spacing>40)spacing/=2
    pad.style.backgroundSize=spacing+'px '+spacing+'px'
    pad.style.backgroundPosition=(x%spacing-spacing/2)+'px '+(y%spacing-spacing/2)+'px'
    ctx.setTransform(ratio*k,0,0,ratio*k,ratio*x,ratio*y)
    ctx.strokeStyle=root.classList.contains('day')?'#142f31':'#f6fbf7'
    for(const s of strokes){
      if(s.box){
        const [l,t,r,b]=s.box
        if((r+s.w)*k+x<0||(b+s.w)*k+y<0||(l-s.w)*k+x>w||(t-s.w)*k+y>h)continue
      }
      line(ctx,s.p,s.w)
    }
    recognition.paint(ctx);syncTools()
  }
  function syncTools(){
    $('sHint').hidden=!!strokes.length
    $('sUndo').disabled=!past.length;$('sRedo').disabled=!future.length
    $('sClear').disabled=!strokes.length
    $('sActual').textContent=(view.k<.01?'<1':Math.round(view.k*100))+'%'
  }
  function schedule(){
    syncTools()
    if(!frame)frame=requestAnimationFrame(paint)
  }
  function choose(tool){
    if(action)return
    mode=tool
    for(const [id,name] of [['sPen','pen'],['sErase','erase'],['sPan','pan'],['sOCR','select']]){
      $(id).classList.toggle('active',name===mode);$(id).setAttribute('aria-pressed',String(name===mode))
    }
    recognition.tool(mode)
    pad.style.cursor=mode==='pan'||space?'grab':mode==='erase'?'cell':'crosshair'
  }
  async function toggle(){
    if(replacing||loading||action||active!==null||!ready||exporting||$('dialog').open)return
    closeActions()
    if(!loaded){
      loading=true
      try{
        size=width
        try{
          const raw=await host('scratchGet')
          if(raw)read(decode(raw))
        }catch(err){
          if(!window.inkHost)throw err
          const backup=await host('backup',{scratch:true})
          try{read(decode(backup));toast('已读取上一次草稿本备份')}
          catch{
            strokes=[];view=home()
            toast('无法读取草稿本。原文件如仍存在，已另存到 Recovery 文件夹。')
          }
        }
        loaded=true
      }catch(err){failure(err);return}
      finally{loading=false}
    }
    const open=!opened()
    for(const el of document.querySelectorAll('main,header,#board'))el.inert=open
    document.activeElement?.blur()
    root.hidden=!open
    host('scratchVisible',{open}).catch(failure)
    if(!open){space=false;if(mode==='select')choose('pen');recognition.close();persist();return}
    recognition.open()
    root.classList.toggle('day',board.classList.contains('day'))
    $('sWidth').value=size;$('sWidthValue').value=size.toFixed(1)
    choose(mode);paint();persist()
  }
  const snapshot=()=>({strokes:strokes.slice(),view:{...view}})
  function rememberScratch(state){
    past.push(state)
    if(past.length>80)past.shift()
    future=[]
  }
  function history(src,dst){
    if(action||!src.length)return
    const state=src.pop()
    dst.push(snapshot())
    strokes=state.strokes
    view=state.view
    recognition.changed();schedule();persist()
  }
  async function clear(){
    if(action||replacing||!strokes.length)return
    replacing=true;root.inert=true;clearTimeout(timer);timer=null
    try{
      // Checkpoint the actual document, including edits made since the last write.
      await host('scratchSet',{text:serialize(),ink:false,restoring:true})
      const empty={version:1,view:home(),size,strokes:[]}
      await host('scratchSet',{text:JSON.stringify(empty),checkpoint:true,ink:false,restoring:true})
      rememberScratch(snapshot())
      recentErasures=[];lastInk=null
      strokes=[];view=home();recognition.changed()
      schedule();replacing=false;persist()
      toast('草稿已清空，按 ⌘Z 或 M6 左上键恢复')
    }catch(e){failure(e)}
    finally{root.inert=false;replacing=false}
  }
  function fit(){
    if(action)return
    if(!strokes.length)view=home()
    else{
      let l=Infinity,t=Infinity,r=-Infinity,b=-Infinity
      for(const {box,w} of strokes){
        l=Math.min(l,box[0]-w);t=Math.min(t,box[1]-w);r=Math.max(r,box[2]+w);b=Math.max(b,box[3]+w)
      }
      const k=Math.min(1,(pad.clientWidth-96)/(r-l),(pad.clientHeight-136)/(b-t))
      view={x:(pad.clientWidth-(l+r)*k)/2,y:(pad.clientHeight-48-(t+b)*k)/2,k}
    }
    moved()
  }
  function zoom(factor,at=[pad.clientWidth/2,pad.clientHeight/2]){
    if(action||!opened()||!finite(factor)||factor<=0)return
    view=zoomAt(view,at,factor);moved()
  }
  window.scratchMagnify=(x,y,d)=>{
    const r=pad.getBoundingClientRect()
    if(opened()&&actionsMenu.hidden&&!$('dialog').open&&y>=r.top)zoom(Math.exp(d),[x-r.left,y-r.top])
  }
  pad.addEventListener('wheel',e=>{
    e.preventDefault()
    if(action)return
    const m=e.deltaMode===1?16:e.deltaMode===2?pad.clientHeight:1
    if(e.ctrlKey||e.metaKey||e.altKey)zoom(Math.exp(Math.max(-1,Math.min(1,-e.deltaY*m*.005))),local(e))
    else{view=panBy(view,-e.deltaX*m,-e.deltaY*m);moved()}
  },{passive:false})
  function hit(s,x,y){
    const [l,t,r,b]=s.box,rad=11/view.k+s.w/2
    if(x<l-rad||x>r+rad||y<t-rad||y>b+rad)return false
    return s.p.some(([u,v],i)=>{
      const [a,c]=s.p[Math.max(i-1,0)],dx=u-a,dy=v-c
      const f=Math.max(0,Math.min(1,((x-a)*dx+(y-c)*dy)/(dx*dx+dy*dy||1)))
      return Math.hypot(x-a-dx*f,y-c-dy*f)<=rad
    })
  }
  function traceScratch(e){
    const pos=local(e)
    if(action.mode==='select')recognition.drag(pos)
    else if(action.mode==='pan'){
      view=panBy(view,pos[0]-action.last[0],pos[1]-action.last[1]);action.last=pos
    }else{
      action.last=pos
      const p=worldPoint(view,pos)
      if(action.mode==='erase')strokes=strokes.filter(s=>!hit(s,...p))
      else{
        const pts=strokes.at(-1).p,last=pts.at(-1)
        if(!last||Math.hypot(p[0]-last[0],p[1]-last[1])*view.k>.65){
          pts.push(p)
          if(action.weight)strokes.at(-1).w=action.weight(e)/view.k
        }
      }
    }
    schedule()
  }
  pad.onpointerdown=e=>{
    const inverted=e.pointerType==='pen'&&e.button===5
    if(replacing||action||e.ctrlKey||(!inverted&&![0,1].includes(e.button))||window.inkPen?.ignore(e))return
    e.preventDefault();clearTimeout(timer);timer=null
    host('scratchBusy').catch(failure)
    document.activeElement?.blur();pad.setPointerCapture(e.pointerId)
    action={id:e.pointerId,last:local(e),mode:inverted?'erase':e.button===1||space?'pan':mode,weight:window.inkPen?.weight(e,size)}
    if(action.mode==='select')recognition.drag(action.last)
    else if(action.mode==='pan')pad.style.cursor='grabbing'
    else{
      action.before=snapshot()
      if(action.mode==='pen')strokes.push({w:size/view.k,p:[]})
      traceScratch(e)
    }
  }
  pad.onpointermove=e=>{
    if(action?.id!==e.pointerId)return
    const events=e.getCoalescedEvents?.()
    for(const sample of events?.length?events:[e])traceScratch(sample)
  }
  // Local hints only. Small changes are never dropped just because a minus sign is short.
  function noteChange(){
    const now=performance.now(), position=worldPoint(view,action.last)
    recentErasures=recentErasures.filter(v=>now-v.time<75000)
    if(action.mode==='erase'&&action.before.strokes.length>strokes.length){
      recentErasures.push({time:now,position})
      if(recentErasures.length>12)recentErasures.shift()
    }
    if(action.mode!=='pen')return
    const stroke=strokes.at(-1)
    const close=recentErasures.filter(v=>Math.hypot(position[0]-v.position[0],position[1]-v.position[1])*view.k<110)
    const newRow=lastInk && (position[1]-lastInk[1])*view.k>26 && position[0]<lastInk[0]
    signal=close.length>=3?'revision':newRow?'line':stroke.p.length<=4?'small':'normal'
    lastInk=position
    if(signal==='revision'){
      labelRevision()
      recentErasures=[]
    }
  }
  function labelRevision(){
    $('sFeedback').textContent='这处改了几次，可点「看一眼」'
  }
  function end(e){
    if(!action||e&&action.id!==e.pointerId)return
    if(e?.type==='pointerup')traceScratch(e)
    if(action.mode==='pen')strokes.at(-1).box=bounds(strokes.at(-1).p)
    if(action.before&&action.before.strokes.length!==strokes.length)rememberScratch(action.before)
    if(action.before)noteChange()
    const finished=action.mode
    action=null
    if(finished==='select')recognition.finish(e?.type==='pointerup')
    else if(finished!=='pan')recognition.changed()
    choose(mode);schedule();persist(finished==='pen' && e?.type==='pointerup')
  }
  pad.onpointerup=pad.onpointercancel=pad.onlostpointercapture=end
  window.addEventListener('blur',()=>{space=false;end();choose(mode)})
  $('sUndo').onclick=()=>history(past,future);$('sRedo').onclick=()=>history(future,past)
  $('sPlus').onclick=()=>zoom(1.25);$('sMinus').onclick=()=>zoom(.8)
  $('sFit').onclick=fit;$('sActual').onclick=()=>zoom(1/view.k)
  $('sClear').onclick=clear;$('sKeys').onclick=showKeys
  $('sWidth').oninput=e=>{size=e.target.valueAsNumber;$('sWidthValue').value=size.toFixed(1);choose('pen')}
  $('sWidth').onchange=e=>{e.target.blur();persist()}
  $('sPen').onclick=()=>choose('pen');$('sErase').onclick=()=>choose('erase');$('sPan').onclick=()=>choose('pan')
  $('leaveScratch').onclick=$('boardScratch').onclick=$('paperScratch').onclick=toggle
  function command(k){
    if(action||replacing)return
    if(k==='b'||k==='d')toggle()
    else if(k==='='||k==='+')zoom(1.25)
    else if(k==='-')zoom(.8)
    else if(k==='0')fit()
    else if(k==='s')persist()
    else toast('先返回作业页再操作作业文件')
  }
  function key(e){
    if(e.key==='Escape'&&action?.mode==='select'){action=null;recognition.finish(false);persist();return}
    if(replacing||action||e.isComposing||e.repeat)return
    closeActions()
    if(recognition.key(e))return
    if(e.key==='F18'||e.code==='KeyH'&&!e.metaKey&&!e.ctrlKey)return choose(mode==='pan'?'pen':'pan')
    if(e.key==='F10'){showKeys();return}
    if(e.key===' '){space=true;choose(mode);return}
    if(e.key==='Escape'||e.key==='F17')return toggle()
    if(e.metaKey){
      if(e.key.toLowerCase()==='z')history(...(e.shiftKey?[future,past]:[past,future]))
      else if(e.key==='/')showKeys()
      else command(e.key)
      return
    }
    const id=({F13:'sUndo',F14:'sRedo',KeyP:'sPen',KeyE:'sErase',KeyH:'sPan',Digit0:'sFit',Equal:'sPlus',Minus:'sMinus'})[e.code]
    if(id)$(id).click()
  }
  document.addEventListener('keydown',e=>{
    if(!opened()||$('dialog').open||e.isComposing)return
    if(e.target===$('sCode')){
      if(!['Escape','F15','F17','F18','F10'].includes(e.key)&&!(e.metaKey&&e.key==='Enter'))return
    }
    if(e.target===$('sDest')&&e.code!=='KeyR'&&!e.key.startsWith('F')&&!e.metaKey)return
    e.stopImmediatePropagation()
    if(e.key==='Tab'||(e.target===$('sWidth')&&e.key.startsWith('Arrow'))||
      (e.target.tagName==='BUTTON'&&e.key==='Enter'&&!e.repeat))return
    e.preventDefault();key(e)
  },true)
  document.addEventListener('keyup',e=>{if(space&&e.key===' '){space=false;choose(mode)}},true)
  new ResizeObserver(()=>{
    if(!opened()||replacing)return
    if(!action)moved()
    else schedule()
  }).observe(pad)
  function items(keys,target){
    if(target?.closest('#sPanel'))return recognition.items(true)
    return [...recognition.items(),null,['画笔','sPen','P'],['整笔擦除','sErase','E'],['抓手平移','sPan','H'],null,
      ['撤销','sUndo','⌘Z',!past.length],['重做','sRedo','⇧⌘Z',!future.length],
      ['清空草稿（可撤销）','sClear','',!strokes.length,true],null,
      ['放大','sPlus','⌘='],['缩小','sMinus','⌘-'],['恢复原大','sActual'],['显示全部','sFit','⌘0'],
      null,['返回','leaveScratch','⌘D'],keys]
  }
  // Render only visible strokes. Neither the desktop nor the editor UI is sampled.
  let initial=null
  function markInitial(value){
    initial=value?new WeakSet(strokes):null
    return !!initial
  }
  function visibleInk(newOnly=false){
    if(replacing||newOnly&&(!initial||initial.has(strokes.at(-1))))return null
    if(!opened()||action||!strokes.length||!pad.clientWidth||!pad.clientHeight)return null
    const w=pad.clientWidth,h=pad.clientHeight,scale=Math.min(2,2048/w,1540/h)
    const out=document.createElement('canvas')
    out.width=Math.ceil(w*scale);out.height=Math.ceil(h*scale)
    const c=out.getContext('2d'),{x,y,k}=view
    c.fillStyle='white';c.fillRect(0,0,out.width,out.height)
    c.setTransform(k*scale,0,0,k*scale,x*scale,y*scale)
    let drawn=false
    for(const s of strokes){
      if(newOnly&&initial.has(s))continue
      const [l,t,r,b]=s.box
      if((r+s.w)*k+x<0||(b+s.w)*k+y<0||(l-s.w)*k+x>w||(t-s.w)*k+y>h)continue
      line(c,s.p,Math.max(1.5/(scale*k),s.w));drawn=true
    }
    if(!drawn)return null
    const [u,v]=strokes.at(-1).p.at(-1)
    return {saved:!timer&&savedSerial===serial,png:out.toDataURL().split(',')[1],latest:u*k+x>=0&&u*k+x<w&&v*k+y>=0&&v*k+y<h}
  }
  return {toggle,serialize,visibleInk,markInitial,recover,syncFrame(){if(opened()&&!action)persist()},get open(){return opened()},get drawing(){return !!action||replacing},command,key,items}
})()
