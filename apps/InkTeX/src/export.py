"""Convert structured blocks into a self-contained UTF-8 document for XeLaTeX."""
import re, sys, json, math, os, subprocess
from pathlib import Path
TEX='/Library/TeX/texbin/xelatex'
HEADER=r"""\documentclass[UTF8,fontset=fandol,zihao=-4,a4paper]{ctexart}
\usepackage[margin=23mm,footskip=12mm]{geometry}
\usepackage{amsmath,amssymb,mathtools,bm,tikz,fancyhdr}
\definecolor{ink}{HTML}{192E35}
\definecolor{jade}{HTML}{116A5F}
\definecolor{rulegray}{HTML}{B9CCC9}
\color{ink}
\ctexset{section={format=\raggedright\large\bfseries,beforeskip=12pt,afterskip=6pt}}
\pagestyle{fancy}\fancyhf{}\renewcommand{\headrulewidth}{0pt}
\fancyfoot[C]{\small\color{jade}\thepage}
\setlength{\parindent}{0pt}\setlength{\parskip}{5pt}
\setlength{\jot}{6pt}\allowdisplaybreaks[2]
\setlength{\emergencystretch}{2em}
\begin{document}
"""
# Keep untrusted OCR or imported math strictly inside a small math vocabulary.
ALLOWED=set(r"""frac dfrac tfrac cfrac sqrt binom dbinom tbinom le ge leq geq geqslant leqslant neq ne approx equiv simeq sim asymp propto cong doteq ll gg lesssim gtrsim in notin ni subset supset subseteq supseteq subsetneq supsetneq to gets mapsto rightarrow leftarrow Rightarrow Leftarrow Leftrightarrow leftrightarrow implies iff longrightarrow Longrightarrow longleftrightarrow Longleftrightarrow uparrow downarrow nearrow searrow nwarrow swarrow neg lnot land lor wedge vee forall exists nexists therefore because emptyset varnothing cup cap bigcup bigcap setminus complement partial nabla infty ell hbar Re Im aleph imath jmath prime degree circ angle triangle square Box perp parallel vert Vert mid lvert rvert lVert rVert langle rangle lfloor rfloor lceil rceil lbrace rbrace lbrack rbrack left right middle big Big bigg Bigg bigl bigr Bigl Bigr biggl biggr Biggl Biggr cdot cdotp times div ast star bullet pm mp oplus otimes odot bigoplus dots ldots vdots cdots ddots dotsb dotsc dotsm colon coloneqq quad qquad enspace thinspace medspace arraystretch displaystyle textstyle scriptstyle scriptscriptstyle sum prod coprod int iint iiint oint intop limits nolimits lim limsup liminf sup inf max min arg det ker dim hom deg gcd lcm mod bmod pmod log ln lg exp sin cos tan cot csc sec arctan arcsin arccos sinh cosh tanh coth Pr text textrm textnormal textbf textit mathrm mathbf mathsf mathtt mathit mathcal mathbb mathfrak mathnormal operatorname boldsymbol bm vec hat widehat tilde widetilde bar overline underline overbrace underbrace overrightarrow overleftarrow dot ddot ddot check breve acute grave mathop mathrel mathbin overset underset stackrel boxed substack phantom vphantom hphantom alpha beta gamma delta epsilon varepsilon zeta eta theta vartheta iota kappa lambda mu nu xi pi varpi rho varrho sigma varsigma tau upsilon phi varphi chi psi omega Gamma Delta Theta Lambda Xi Pi Sigma Upsilon Phi Psi Omega varGamma varDelta varTheta varLambda varXi varPi varSigma varUpsilon varPhi varPsi varOmega""".split())-{'degree','arraystretch','lcm'}
ENV={'aligned','gathered','matrix','pmatrix','bmatrix','vmatrix','Bmatrix','Vmatrix','smallmatrix','cases'}
def escape(s):
    trans={c:'\\'+c for c in '#$%&_{}'}
    trans.update({'\\':r'\textbackslash{}','~':r'\textasciitilde{}','^':r'\textasciicircum{}','\n':'\\par\n'})
    return ''.join(trans.get(c,c) for c in s if c=='\n' or ord(c)>=32)
def mathbody(s):
    s=s.strip()
    if not s or len(s)>16000 or '^^' in s: raise ValueError('请检查公式长度或连续上标')
    level=0;envs=[];i=0
    while i<len(s):
        c=s[i]
        if c=='\\':
            m=re.match(r'\\([a-zA-Z]+|[\\!,;:{}%#&$| _/>])',s[i:])
            if not m:raise ValueError('请检查反斜线后面的命令')
            cmd=m[1];i+=len(m[0])
            if cmd in ('begin','end'):
                env=re.match(r'\{([A-Za-z]+)\}',s[i:])
                if not env or env[1] not in ENV: raise ValueError('只支持常用数学环境，如 aligned、cases 和矩阵')
                if cmd=='begin':envs.append((env[1],level))
                elif not envs or envs.pop()!=(env[1],level):raise ValueError('环境未成对')
                i+=len(env[0])
            elif cmd.isalpha() and cmd not in ALLOWED:raise ValueError('暂不支持命令 \\' + cmd)
            continue
        if c in '#%$' or (ord(c)<32 and c not in '\n\t'):raise ValueError('请只输入公式主体，不加 $ 或注释')
        level+=(c=='{')-(c=='}')
        if level<0 or level>80:raise ValueError('请检查花括号')
        i+=1
    if level or envs:raise ValueError('请检查括号或公式环境')
    return s
def picture(paths,widths=None):
    pts=[(float(x),float(y)) for line in paths for x,y in line]
    if not pts or len(pts)>75000 or any(not(0<=x<=960 and 0<=y<=480) for x,y in pts):raise ValueError('请检查插图笔迹')
    xs,ys=zip(*pts);l=min(xs);t=min(ys)
    scale=min(.18,140/(max(xs)-l+1))
    lines=[r'\begin{center}\begin{tikzpicture}[line cap=round,line join=round,line width=.75pt,x=1mm,y=-1mm]']
    if widths is not None and (len(widths)!=len(paths) or any(not 0<v<=20 for v in widths)):
        raise ValueError('请检查插图笔粗')
    for i,line in enumerate(paths):
        tick='' if widths is None else '[line width=%.3fpt]'%max(.15,widths[i]*.24)
        coords=['(%.2f,%.2f)'%((x-l)*scale,(y-t)*scale) for x,y in line]
        if len(coords)>1:lines.append(r'\draw'+tick+' '+' -- '.join(coords)+';')
        elif coords:
            size='.4mm' if widths is None else '%.3fpt'%max(.12,widths[i]*.12)
            lines.append(r'\fill '+coords[0]+' circle ('+size+');')
    return '\n'.join(lines+[r'\end{tikzpicture}\end{center}'])
def document(doc):
    m=doc['meta'];lines=[HEADER,r'{\LARGE\bfseries '+escape(m['title'] or '数学作业')+r'}\par']
    details=[escape(v) for v in (m.get(k,'') for k in ('course','name','number','date')) if v]
    if details:lines.append(r'{\small\color{jade}'+r'\quad\textbar\quad '.join(details)+r'}\par')
    lines.append(r'{\color{rulegray}\hrule}\vspace{3mm}')
    for q in doc['questions']:
        if not q['blocks']:continue
        title=escape(q['title'])
        lines.append(r'\section*{\large\color{jade}'+title+'}')
        for b in q['blocks']:
            try:
                if b['type']=='text':lines.append(escape(b['text'])+r'\par')
                elif b['type']=='figure':lines.append(picture(b['paths'],b.get('widths') if b.get('variableWidth') else None))
                elif b['type']=='math':lines.append('\\[\n'+mathbody(b['body'])+'\n\\]')
                else: raise ValueError('未知内容类型')
            except ValueError as err:raise ValueError(q['title']+'：'+str(err))
    return '\n'.join(lines+['\\end{document}\n'])
def compile_doc(doc,fmt):
    source=document(doc)
    Path('main.tex').write_text(source,encoding='utf8')
    if fmt=='tex':return
    env={'PATH':'/Library/TeX/texbin:/usr/bin:/bin','HOME':str(Path.home()),'openin_any':'p','openout_any':'p','LANG':'en_US.UTF-8'}
    p=subprocess.run([TEX,'-no-shell-escape','-interaction=nonstopmode','-halt-on-error','-file-line-error','main.tex'],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=40,env=env)
    log=p.stdout.decode(errors='replace')
    if p.returncode:
        msg=re.search(r'main\.tex:(\d+): (.*)',log)
        if msg:
            line=int(msg[1]);context=source.splitlines()[max(0,line-4):line]
            raise ValueError('排版出错，检查 '+(' '.join(context))[:105]+' · '+msg[2][:100])
        raise ValueError('XeLaTeX 编译失败：'+log[-200:])
    if 'Missing character:' in log:raise ValueError('存在字体无法显示的字符，请改用 LaTeX 命令：'+log.split('Missing character:')[1].split('\n')[0][:85])
    if re.search(r'Overfull \\hbox \((?:[1-9]\d+|\d{3,})\.',log):raise ValueError('有一行超出页边距，请将较长的公式拆成两行')
if __name__=='__main__':
    try:
        req=json.load(sys.stdin);compile_doc(req['doc'],req['format'])
        print('{}')
    except Exception as e:print(json.dumps({'error':str(e)[:300]}))
