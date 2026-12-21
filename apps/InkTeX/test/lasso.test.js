const assert=require('node:assert/strict')
const test=require('node:test')
const lasso=require('../src/ui/lasso')
function stroke(p){
  const x=p.map(a=>a[0]),y=p.map(a=>a[1])
  return {p,box:[Math.min(...x),Math.min(...y),Math.max(...x),Math.max(...y)]}
}
const l=[[0,0],[80,0],[80,30],[30,30],[30,80],[0,80]]
test('freehand concavity excludes neighbors, punctuation dots count, both directions',()=>{
  const ink=[[[16,12],[16,24]],[[5,5]],[[41,41],[60,44]],[[6,65],[20,59]],[[12,53],[18,85]]].map(stroke)
  for(const ring of [l,l.slice().reverse()])assert.deepEqual(lasso(ink,ring),[0,1,3,4])
})
test('long strokes crossing the selection and a few stray points stay out',()=>{
  const lines=[[[-400,10],[400,10]],[[7,9],[9,10],[11,10],[240,7]],[[4,3],[90,3]]]
  assert.deepEqual(lasso(lines.map(stroke),l),[2])
})
test('negative coordinates and imperfectly closed circles',()=>{
  const loop=Array.from({length:30},(_,i)=>[-80+50*Math.sin(i*.2),-150+50*Math.cos(i*.2)])
  const strokes=[stroke([[-82,-150]]),stroke([[-144,-185]])]
  assert.deepEqual(lasso(strokes,loop),[0])
  assert.deepEqual(lasso(strokes,loop.slice(0,2)),[])
})
