const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs'),vm=require('node:vm')
test('frame keeps board proportions at minimum, fullscreen and embedded sizes',()=>{
  const c={window:{}}
  vm.runInNewContext(fs.readFileSync('src/ui/frame.js','utf8'),c)
  const size=c.window.previewFrame||c.previewFrame
  for(const [w,h] of [[1420,762],[960,495],[1024,1200],[600,279],[350,119],[40,42],[1920,1080]]){
    for(const k of [.24,.41,.53,.82,.86]){
      const r=size(w,h,k)
      assert.ok(r.width>0&&r.height>0&&r.width<=w-23.99&&r.height<=h-23.99)
      assert.ok(Math.abs(r.width/w-r.height/h)<.001)
      if(w>=960&&h>=495)assert.ok(r.width>=355.99&&r.height>=167.99)
    }
  }
})
