function alignMath(raw){
  if(typeof raw!=='string')throw new TypeError('Expected a string')
  const lines=raw.split(/\r?\n/).map(l=>l.trim()).filter(Boolean)
  const s=lines.join('\n')
  // Existing multiline environments must keep their internal line breaks.
  const singleSplit=/^\\begin\{split\}[\s\S]*\\end\{split\}$/
  const standalone=l=>singleSplit.test(l)?l.replace(/^\\begin\{split\}/,'\\begin{aligned}').replace(/\\end\{split\}$/,'\\end{aligned}'):l
  if(lines.length<2)return standalone(s)
  if(lines.some(l=>(l.match(/\\begin\s*\{/g)||[]).length!==(l.match(/\\end\s*\{/g)||[]).length)){
    return singleSplit.test(s)?standalone(s):raw.trim()
  }
  const relations=/^\\(?:leq?|leqslant|geq?|geqslant|ne|neq|sim|simeq|approx|equiv|Rightarrow|Leftrightarrow|implies|iff|to|rightarrow|in|subseteq|coloneqq|propto|cong|asymp)(?![a-zA-Z])/
  function row(value){
    const l=standalone(value)
    let depth=0,at=-1,bracket=0,env=0
    for(let i=0;i<l.length;i++){
      let c=l[i]
      if(c==='\\'){
        const m=/^\\(begin|end)\s*\{[A-Za-z*]+\}/.exec(l.slice(i))
        if(m){env+=m[1]==='begin'?1:-1;i+=m[0].length-1;continue}
      }
      if(env)continue
      if(c==='\\'&&l[i+1]&&!/[a-z]/i.test(l[i+1])){i++;continue}
      if(c==='{')depth++
      if(c==='}')depth--
      if(!depth&&c==='[')bracket++
      if(!depth&&c===']'&&bracket)bracket--
      if(depth||bracket)continue
      if(c==='&')return l
      if(at<0&&('=<>'.includes(c)||relations.test(l.slice(i))))at=i
    }
    return at<0?'&'+l:l.slice(0,at)+'&'+l.slice(at)
  }
  return '\\begin{aligned}\n'+lines.map(row).join(' \\\\\n')+'\n\\end{aligned}'
}
if(typeof module!=='undefined')module.exports=alignMath
