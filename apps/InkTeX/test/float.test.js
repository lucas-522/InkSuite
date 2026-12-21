const assert=require('node:assert/strict'),test=require('node:test')
global.alignMath=require('../src/ui/align')
const {previewCopy,fitContent}=require('../src/ui/float')
const katex=require('katex')
const block={type:'math',text:String.raw`\begin{split}f(x_{0})&\leq\frac{1}{2}[f(x_{0}+h)+f(x_{0}-h)]\\2f(x_{0})&\leq f(x_{0}+h)+f(x_{0}-h)\end{split}`}
test('two-line inequalities render, copy raw or standalone, leave ink text unchanged',()=>{
  const original=block.text
  const body=previewCopy(block)
  assert.equal(body,original.replaceAll('split','aligned'))
  assert.equal(previewCopy(block,'raw'),original)
  assert.equal(previewCopy(block,'display'),'\\[\n'+body+'\n\\]')
  assert.ok(katex.renderToString(body,{displayMode:true}).includes('katex-html'))
  assert.equal(original,block.text)
})
test('copy preserves text, single line math and nested matrices',()=>{
  for(const text of ['x+1',String.raw`\begin{pmatrix}1&0\\0&1\end{pmatrix}`])
    assert.equal(previewCopy({type:'math',text}),text)
  assert.equal(previewCopy({type:'text',text:' 取极限\n即可。'}),' 取极限\n即可。')
  assert.ok(previewCopy({type:'math',text:'x=1\ny=2'}).includes('x&=1'))
})
test('fit long, tall, wide and short formulas in both dimensions',()=>{
  for(const [w,h] of [[356,126],[570,271],[1120,570]]){
    for(const [x,y] of [[1920,98],[28,991],[792,284],[45,39],[540,97]]){
      const s=fitContent(w,h,x,y)
      assert.ok(s>0&&s<=1&&s*x<=w-27.99&&s*y<=h-19.99)
    }
  }
})
