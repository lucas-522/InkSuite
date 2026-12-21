"""Recognize a detached approach condition below a handwritten limit operator."""
import re
from limittext import normalize_limit
from rows import stroke_boxes

# Only disambiguate a looped l when a limit condition supplies context.
HEAD=re.compile(r'^(?:\\lim(?![A-Za-z])|(?:\\ell\s*|[l1I]\s*)i\s*m(?![A-Za-z]))\s*')
ARROW=re.compile(r'\\(?:rightarrow|longrightarrow|to)(?![a-zA-Z])|→')

def normalize_math(text):
    match=HEAD.match(text)
    if match and text[match.end():].startswith('_'):
        tail=text[match.end():]
        candidate=normalize_limit('lim'+tail)
        if candidate.startswith(r'\lim_'):
            return candidate
    return normalize_limit(text)

def _region(boxes,group):
    return (min(boxes[j][0] for j in group),min(boxes[j][1] for j in group),
            max(boxes[j][2] for j in group),max(boxes[j][3] for j in group))

def is_condition(top,bottom,text):
    l,t,r,b=top
    x,y,u,v=bottom
    h=max(1,b-t)
    if y-b>1.05*h or y<t+.56*h or v-y>1.3*h:return False
    # A subscript sits under the operator at the start of the line, not under the operand.
    if not (l-1.4*h<=(x+u)/2<=min(r+.6*h,l+2.3*h) and u-x<=5.5*h):return False
    parts=ARROW.split(text)
    if len(parts)!=2 or not all(p.strip() for p in parts):return False
    if re.search(r'[&=,;<>]|\\\\|\\(?:begin|end|lim|text|Rightarrow|implies)\b',text):return False
    return text.count('{')==text.count('}')

def join_limits(lines,groups,paths,widths):
    """Join only a short, spatially adjacent arrow clause. Keep other rows intact."""
    boxes=stroke_boxes(paths,widths)
    combined=[]
    i=0
    while i<len(lines):
        top=lines[i]
        match=HEAD.match(top)
        if match and i+1<len(lines) and not top[match.end():].startswith(('_','^',r'\limits')):
            condition=lines[i+1].strip()
            if is_condition(_region(boxes,groups[i]),_region(boxes,groups[i+1]),condition):
                condition=condition.replace('→',r'\to ')
                top=r'\lim_{'+condition+'}'+top[match.end():]
                i+=1
        combined.append(normalize_math(top))
        i+=1
    return '\n'.join(combined)
