'use strict'
;(function(scope){
  function dimensions(...xs){
    if(!xs.every(x=>Number.isFinite(x)&&x>0))throw RangeError('Invalid viewport dimensions')
  }
  function fit(width,height,frame){
    dimensions(width,height,frame?.w,frame?.h)
    const ratio=Math.min(960/width,480/height)
    const w=Math.min(960,width*ratio),h=Math.min(480,height*ratio)
    const scale=Math.min(w/frame.w,h/frame.h)
    return {w,h,scale,dx:(w-frame.w*scale)/2,dy:(h-frame.h*scale)/2}
  }
  function remap(paths,{scale,dx,dy}){
    return paths.map(path=>path.map(([x,y])=>[x*scale+dx,y*scale+dy]))
  }
  function point(x,y,width,height,frame){
    dimensions(width,height,frame?.w,frame?.h)
    const limit=t=>Math.min(1,Math.max(0,t))
    return [limit(x/width)*frame.w,limit(y/height)*frame.h]
  }
  const api={fit,remap,point}
  if(typeof module!=='undefined')module.exports=api
  else scope.InkViewport=api
})(globalThis)
