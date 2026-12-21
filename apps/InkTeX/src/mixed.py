"""Combine local Chinese word boxes with stroke-based math, one row at a time."""
import re
from rows import stroke_boxes
from limits import join_limits

def recognize_mixed(paths, widths, groups, spans, recognize):
    boxes=stroke_boxes(paths,widths)
    centers=[((x+r)/2,(y+b)/2) for x,y,r,b in boxes]
    labels={}
    # A Vision word may span multiple glyphs. Assign it once, in the row
    # containing the most ink centers. Leave unrelated strokes to the math model.
    for span in spans:
        word=span['word']
        if not re.fullmatch(r'[\u3400-\u9fff]{2,}',word):continue
        l,t,r,b=span['box']
        pad=max(1,(b-t)*.07)
        members=[{i for i in row if l-pad<=centers[i][0]<=r+pad and t-pad<=centers[i][1]<=b+pad} for row in groups]
        chosen=max(members,key=len)
        if not chosen or chosen.intersection(labels):continue
        first=min(chosen,key=lambda i:centers[i][0])
        for i in chosen:labels[i]=first,word
    output=[]
    for group in groups:
        pieces=[];seen=set();pending=[]
        def flush():
            if pending:
                pieces.append(recognize(sorted(pending)).strip())
                pending.clear()
        for i in sorted(group,key=lambda i:centers[i][0]):
            if i not in labels:
                pending.append(i)
            else:
                key,word=labels[i]
                if key in seen:continue
                seen.add(key);flush()
                pieces.append(r'\text{'+word+'}')
        flush()
        output.append(r'\quad '.join(pieces))
    return join_limits(output,groups,paths,widths)
