'use strict'
// Only the gesture lives in screen pixels. Store its contour in world coordinates.
function lassoIndices(strokes,loop){
  if(loop.length<3)return []
  const xs=loop.map(p=>p[0]),ys=loop.map(p=>p[1])
  const left=Math.min(...xs),right=Math.max(...xs),top=Math.min(...ys),bottom=Math.max(...ys)
  function inside(x,y){
    let hit=false
    for(let i=0,j=loop.length-1;i<loop.length;j=i++){
      const [u,v]=loop[i],[a,b]=loop[j]
      if((v>y)!==(b>y)&&x<(a-u)*(y-v)/(b-v)+u)hit=!hit
    }
    return hit
  }
  const selected=[]
  const step=Math.max(right-left,bottom-top)/40
  if(!(step>0))return []
  strokes.forEach(({p,box},i)=>{
    const [l,t,r,b]=box
    if(r<left||l>right||b<top||t>bottom)return
    // Test by length, so a line crossing the loop at high sample density stays out.
    let length=0,within=0
    for(let j=1;j<p.length;j++){
      const [x,y]=p[j-1],dx=p[j][0]-x,dy=p[j][1]-y
      const d=Math.hypot(dx,dy)
      length+=d
      const n=Math.min(96,Math.ceil(d/step))
      for(let h=0;h<n;h++){
        const f=(h+.5)/n
        if(inside(x+dx*f,y+dy*f))within+=d/n
      }
    }
    if(length?within/length>=.6:inside(...p[0]))selected.push(i)
  })
  return selected
}
if(typeof module!=='undefined')module.exports=lassoIndices
