const test=require('node:test'), assert=require('node:assert/strict')
const align=require('../src/ui/align')
const tex=require('katex')
test('data validation and single line',()=>{
  assert.throws(()=>align(0),TypeError)
  assert.equal(align('   \n '),'')
  assert.equal(align('  \\int_0^1 x dx  '),'\\int_0^1 x dx')
})
test('ignore equations in limits and nested groups',()=>{
  const s=align('\\sum_{i=1}^{n}i=\\frac{n(n+1)}{2}\n\\geq 1')
  assert.equal(s,'\\begin{aligned}\n\\sum_{i=1}^{n}i&=\\frac{n(n+1)}{2} \\\\\n&\\geq 1\n\\end{aligned}')
  assert.ok(tex.renderToString(s))
})
test('preserve matrices, escapes and existing alignment',()=>{
  const m='\\begin{pmatrix}\n a & b \\\\ c & d\n\\end{pmatrix}'
  assert.equal(align(m),m)
  const s=align('x&=1\n a\\&b=2')
  assert.ok(s.includes('x&=1')&&s.includes('a\\&b&=2'))
})
test('multiline equations with a matrix or split on one line',()=>{
  const s=align('A=\\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}\nx=1')
  assert.ok(s.startsWith('\\begin{aligned}\nA&='))
  assert.ok(tex.renderToString(s,{displayMode:true}))
  const t=align('a=0\n\\begin{split}b&=1\\\\c&=2\\end{split}')
  assert.ok(t.includes('a&=0')&&!t.includes('split'))
  assert.ok(tex.renderToString(t,{displayMode:true}))
})
