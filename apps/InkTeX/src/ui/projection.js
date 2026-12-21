'use strict'
// The saved document always uses the original 960 × 480 coordinates.
// Only the projection changes when the window resizes or the view switches.
function projection(width,height,block){
  const area=InkViewport.fit(width,height,{w:960,h:480})
  let scale=1
  for(let i=0;i<block.paths.length;i++){
    const radius=block.widths[i]/2
    for(const [x,y] of block.paths[i]){
      scale=Math.min(scale,area.w/(2*(Math.abs(x-480)+radius)),area.h/(2*(Math.abs(y-240)+radius)))
    }
  }
  return {w:area.w,h:area.h,scale,dx:area.w/2-480*scale,dy:area.h/2-240*scale}
}
function normalizeBoard(block,view){
  // Only rebase if ink would lie outside the smaller viewport. Do this once
  // before a stroke, never just for viewing or exporting an existing draft.
  if(view.scale>=1-1e-8)return
  const scale=view.scale
  block.paths=InkViewport.remap(block.paths,{...view,w:960,h:480,dx:480*(1-scale),dy:240*(1-scale)})
  block.widths=block.widths.map(v=>v*scale)
}
function boardPoint(x,y,width,height,view){
  const [u,v]=InkViewport.point(x,y,width,height,view)
  return [Math.max(0,Math.min(960,Math.round((u+480-view.w/2)*100)/100)),
          Math.max(0,Math.min(480,Math.round((v+240-view.h/2)*100)/100))]
}
if(typeof module!=='undefined')module.exports={projection,normalizeBoard,boardPoint}
