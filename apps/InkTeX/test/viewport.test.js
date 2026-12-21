const test=require('node:test')
const assert=require('node:assert/strict')
global.InkViewport=require('../src/ui/viewport')
const {projection,boardPoint,normalizeBoard}=require('../src/ui/projection')
const block=()=>({paths:[[[0,0],[960,0],[0,480],[960,480],[480,240]]],widths:[5]})
const near=(a,b)=>assert.ok(Math.abs(a-b)<.011,[a,b].join(' vs '))
test('fit and projection across screen sizes',()=>{
  for(const [w,h] of [[600,300],[1100,680],[960,490],[960,880],[2200,500],[1512,835]]){
    const b=block(), saved=JSON.stringify(b), v=projection(w,h,b)
    near(v.w/v.h,w/h)
    const p=InkViewport.remap(b.paths,v)[0]
    near((p[1][0]-p[0][0])/(p[2][1]-p[0][1]),2)
    for(const [x,y] of p)assert.ok(x>=0&&y>=0&&x<=v.w&&y<=v.h)
    assert.equal(JSON.stringify(b),saved)
    normalizeBoard(b,v)
    for(const [i,[x,y]] of p.entries()){
      const point=boardPoint(x*w/v.w,y*h/v.h,w,h,v)
      near(point[0],b.paths[0][i][0]);near(point[1],b.paths[0][i][1])
    }
    const copy=JSON.stringify(b)
    for(let n=0;n<100;n++)normalizeBoard(b,projection(w,h,b))
    assert.equal(JSON.stringify(b),copy)
  }
})
test('pointer edges, no dead zones',()=>{
  const v=projection(1400,790,{paths:[]})
  for(const [x,y] of [[0,0],[1400,790],[700,395],[1100,0],[9,760],[-150,1110]]){
    const [a,b]=boardPoint(x,y,1400,790,v)
    near(a+v.dx,Math.min(1400,Math.max(x,0))*v.w/1400)
    near(b+v.dy,Math.min(790,Math.max(y,0))*v.h/790)
  }
})
test('invalid size and portrait',()=>{
  for(const w of [Infinity,-1,NaN,0])assert.throws(()=>projection(w,800,block()),RangeError)
  near(InkViewport.fit(400,800,{w:960,h:480}).w,240)
})
