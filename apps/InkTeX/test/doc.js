const fs=require('node:fs'),align=require('../src/ui/align')
const app=fs.readFileSync('src/ui/app.js','utf8')
const grab=(a,b)=>app.slice(app.indexOf(a),app.indexOf(b,app.indexOf(a)))
const doc=Function(grab('const emptyBlock','let doc=fresh')+grab('function sample()', 'function validate(')+'return sample()')()
doc.meta.date='2026-12-21'
doc.meta.name='示例同学'
doc.meta.number='2026_01'
doc.questions.forEach(q=>q.blocks.forEach(b=>{if(b.type==='math')b.body=align(b.text)}))
fs.writeFileSync('work/demo.json',JSON.stringify({format:'pdf',doc}))
