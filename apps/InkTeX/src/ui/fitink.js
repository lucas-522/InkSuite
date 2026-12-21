'use strict'
function fitInk(strokes){
  let l=Infinity,t=Infinity,r=-Infinity,b=-Infinity
  for(const {box,w} of strokes){
    l=Math.min(l,box[0]-w/2);t=Math.min(t,box[1]-w/2);r=Math.max(r,box[2]+w/2);b=Math.max(b,box[3]+w/2)
  }
  const k=Math.min(2,928/(r-l),448/(b-t)),x=(l+r)/2,y=(t+b)/2
  return {paths:strokes.map(s=>s.p.map(([u,v])=>[480+(u-x)*k,240+(v-y)*k])),
    widths:strokes.map(s=>Math.min(20,Math.max(.1,s.w*k)))}
}
