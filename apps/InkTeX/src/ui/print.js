'use strict'
// The document is data. Imported prose never becomes HTML or a resource URL.
function add(parent, tag, text) {
  const node = document.createElement(tag)
  if (text !== undefined) node.textContent = text
  parent.append(node)
  return node
}

function figure(block) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg')
  let left=Infinity, right=-Infinity, top=Infinity, bottom=-Infinity, count=0
  for (const [i,line] of block.paths.entries()) {
    if (!line.length) continue
    for (const [x,y] of line) {
      if (!Number.isFinite(x) || !Number.isFinite(y) || x<0 || x>960 || y<0 || y>480 || ++count>75000)
        throw Error('请检查插图笔迹')
      left=Math.min(left,x); right=Math.max(right,x); top=Math.min(top,y); bottom=Math.max(bottom,y)
    }
    const path = document.createElementNS(svg.namespaceURI, 'path')
    path.setAttribute('d',line.map(([x,y],n)=>(n?'L':'M')+x+' '+y).join(' ')+(line.length===1?'l0.01 0':''))
    const w = block.variableWidth ? block.widths[i] : 1.5
    if (!Number.isFinite(w) || w<=0 || w>20) throw Error('请检查插图笔粗')
    path.setAttribute('stroke-width',String(w))
    svg.append(path)
  }
  if (!count) throw Error('插图为空')
  const w=right-left+24, h=bottom-top+24
  const scale=Math.min(0.54,445/w)
  svg.setAttribute('viewBox',[left-12,top-12,w,h].join(' '))
  svg.setAttribute('width',String(w*scale)); svg.setAttribute('height',String(h*scale))
  for (const [key,value] of Object.entries({fill:'none',stroke:'#19353b','stroke-linejoin':'round','stroke-linecap':'round'}))
    svg.setAttribute(key,value)
  return svg
}

async function paginate(doc) {
  try {
    document.body.replaceChildren()
    const pages=[]
    let body
    function next() {
      if (pages.length>=300) throw Error('超过 300 页，请分次导出')
      const page=add(document.body,'article')
      body=add(page,'main')
      pages.push(add(page,'footer'))
    }
    const fits = () => body.scrollHeight <= body.clientHeight && body.scrollWidth <= body.clientWidth+1
    const m=doc.meta
    next()
    const header=add(body,'header')
    add(header,'h1',m.title||'数学作业')
    add(header,'aside',[m.course,m.name,m.number,m.date].filter(Boolean).join('   ·   '))
    if (!fits()) throw Error('标题过长，请缩短后再导出')
    let heading=null
    function move(node) {
      node.remove()
      if (heading) heading.remove()
      next()
      if (heading) body.append(heading)
      body.append(node)
    }
    function prose(text) {
      // Split oversized paragraphs only at a grapheme boundary.
      const chars=Array.from(new Intl.Segmenter('zh',{granularity:'grapheme'}).segment(text),s=>s.segment)
      let pos=0
      do {
        const p=add(body,'p')
        let low=0, high=Math.min(4096,chars.length-pos)
        while (low<high) {
          const mid=Math.ceil((low+high)/2)
          p.textContent=chars.slice(pos,pos+mid).join('')
          if (fits()) low=mid
          else high=mid-1
        }
        if (!low && pos<chars.length) {
          p.textContent=chars[pos]
          move(p)
          if (!fits()) throw Error('文字过宽')
          p.remove()
          continue
        }
        p.textContent=chars.slice(pos,pos+low).join('')
        pos+=low
        heading=null
        if (pos<chars.length) next()
      } while (pos<chars.length)
    }
    for (const question of doc.questions) {
      if (!question.blocks.length) continue
      heading=add(body,'h2',question.title)
      for (const b of question.blocks) {
        if (b.type==='text') {prose(b.text); continue}
        let node
        if (b.type==='math') {
          node=add(body,'div')
          node.className='math'
          try {
            katex.render(b.body,node,{displayMode:true,output:'html',trust:false,
              strict:'ignore',throwOnError:true,maxSize:20,maxExpand:600})
          } catch {throw Error(question.title+' 的公式无法排版，请先在预览中校对')}
          void node.offsetHeight
          await document.fonts.ready
          let size=12
          while (node.scrollWidth>body.clientWidth+1 && size>8) node.style.fontSize=(size-=0.5)+'px'
          if (node.scrollWidth>body.clientWidth+1) throw Error(question.title+' 的公式太长，请分行')
        } else if (b.type==='figure') {
          node=figure(b);body.append(node)
        } else throw Error('未知的内容类型')
        if (!fits()) move(node)
        if (!fits()) throw Error(question.title+' 的内容超过单页，请拆成两条')
        heading=null
      }
    }
    pages.forEach((item,i)=>item.textContent=(i+1)+'  /  '+pages.length)
    await document.fonts.ready
    return {count:pages.length}
  } catch(e) {return {error:String(e.message||'无法排版').slice(0,160)}}
}
