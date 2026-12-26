// Generate a single offline document from the same reviewed Markdown GitHub displays.
import {readFileSync, writeFileSync} from 'node:fs'
import {marked} from 'marked'
import assert from 'node:assert/strict'

const version=readFileSync('windows/VERSION','utf8').trim()
const source=readFileSync('docs/Windows.md','utf8')
const sections=[]
const toID=s=>s.trim().toLowerCase().replace(/\s+/g,'-')
const web='https://github.com/lucas-522/InkSuite/blob/v'+version+'/'
const external={'WindowsQA.md':'docs/WindowsQA.md','WindowsBuild.md':'docs/WindowsBuild.md','../windows/THIRD-PARTY.txt':'windows/THIRD-PARTY.txt'}
let count=0
const content=marked.parse(source,{gfm:true})
  .replace(/<h2>([^<]+)<\/h2>/g,(_,name)=>{
    const id=toID(name)
    sections.push({name,id})
    return '<h2 id="'+id+'">'+name+'</h2>'
  })
  .replace(/src="windows-images\/([\w-]+\.png)"/g,(_,image)=>{
    ++count
    return 'src="data:image/png;base64,'+readFileSync('docs/windows-images/'+image).toString('base64')+'"'
  })
  .replace(/href="([^"]+)"/g,(_,url)=>{
    if(url.startsWith('#'))assert(sections.some(s=>'#'+s.id===decodeURIComponent(url)),'Unknown section: '+url)
    else if(!url.startsWith('https://')){
      assert(Object.hasOwn(external,url),'Unexpected link: '+url)
      url=web+external[url]
    }
    return 'href="'+url+'"'
  })
  .replaceAll('<table>', '<div class="table"><table>').replaceAll('</table>', '</table></div>')
assert(count>=3 && sections.length>=5)
assert(!/<script|<iframe|src="(?!data:image\/png)/i.test(content))
const menu=sections.map(({name,id},i)=>'<a href="#'+id+'"><span>'+String(i+1).padStart(2,'0')+'</span>'+name+'</a>').join('\n')
const html=[
  '<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">',
  '<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="referrer" content="no-referrer">',
  '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; img-src data:; style-src \'unsafe-inline\'; base-uri \'none\'; form-action \'none\'">',
  '<title>InkSuite · Windows 使用指南</title><style>',readFileSync('windows/guide.css','utf8'),'</style></head>',
  '<body id="top"><nav aria-label="目录"><a href="#top" class="logo">InkSuite</a><small>Windows x64<br>'+version+'</small>',
  menu,'</nav><main><div class="edition">WINDOWS 　/　 使用手册</div>',content,
  '<footer><a href="#top">回到顶部 ↑</a>　图文可离线阅读，访问外部链接需要网络。</footer></main></body></html>'
].join('\n')
writeFileSync(process.argv[2],html)
console.log('Offline guide:',sections.length,'sections,',count,'embedded screenshots')
