"""Group complete pen strokes before rendering each handwritten equation."""
from math import isfinite
from statistics import median
from anchors import equals_pairs

def stroke_boxes(paths,widths):
    if (not isinstance(paths,list) or not isinstance(widths,list) or not paths
            or len(paths)!=len(widths) or len(paths)>2500):
        raise ValueError('请分几次写入公式')
    boxes=[]
    count=0
    for path,w in zip(paths,widths):
        count+=len(path)
        if (not path or count>180000 or not isfinite(w) or not 0<w<=20
                or any(len(p)!=2 or not 0<=p[0]<=960 or not 0<=p[1]<=480 for p in path)):
            raise ValueError('笔迹数据不完整或过长，请检查画布')
        xs,ys=zip(*path)
        boxes.append((min(xs),min(ys),max(xs),max(ys)))
    return boxes

def group_strokes(paths,widths):
    boxes=stroke_boxes(paths,widths)
    original=[list(range(len(paths)))]
    weight=median(widths)
    heights=sorted(b-t for l,t,r,b in boxes if b-t>=1.55*weight and b-t>=.36*(r-l))
    if len(heights)<2:return original
    unit=max(2.5*weight,heights[int(.55*len(heights))])
    cy=[(t+b)/2 for l,t,r,b in boxes]
    def width(i):return boxes[i][2]-boxes[i][0]
    def height(i):return boxes[i][3]-boxes[i][1]
    def span(group):return max(boxes[i][2] for i in group)-min(boxes[i][0] for i in group)
    # Dots must not create independent lines. Reattach punctuation after grouping.
    body=[i for i in range(len(paths)) if max(width(i),height(i))>=.19*unit]
    if len(body)<4:return original
    pairs=equals_pairs(boxes,unit)
    # A bar with ink on both sides and overlapping its x extent belongs with
    # its numerator and denominator. A minus or an equals sign alone is not a bar.
    bars=[]
    for i in body:
        if width(i)<.65*unit or height(i)>.24*width(i):continue
        l,t,r,b=boxes[i]
        above=[];below=[]
        for j in body:
            if i==j:continue
            a,c,d,f=boxes[j]
            if min(r,d)-max(l,a)<-.08*unit:continue
            if height(j)<.25*unit:continue
            if 0<cy[i]-cy[j]<1.7*unit and f<=cy[i]+.18*unit and cy[i]-f<.8*unit:above.append(j)
            if 0<cy[j]-cy[i]<1.7*unit and c>=cy[i]-.18*unit and c-cy[i]<.8*unit:below.append(j)
        if above and below:
            bars.append((max(cy[j] for j in above),min(cy[j] for j in below)))
    ordered=sorted(body,key=cy.__getitem__)
    cuts=[]
    for i,j in zip(ordered,ordered[1:]):
        gap=cy[j]-cy[i]
        if gap<.55*unit:continue
        y=(cy[i]+cy[j])/2
        if any(a<y<b for a,b in bars) or any(cy[a]<y<cy[b] for a,b in pairs):continue
        # Brackets, integral signs and vertical rules can span matrix rows.
        if any(t<y-.66*unit and b>y+.66*unit for _,t,_,b in boxes):continue
        cuts.append((gap,y))
    def supports(group,y):
        near=[i for i in group if abs(cy[i]-y)<3.6*unit]
        if len(near)<2:near=group
        if len(near)<2:return False,False,0
        anchor=any(i in near and j in near for i,j in pairs)
        tall=sum(height(i)>.46*unit for i in near)
        meaningful=span(near)>=1.25*unit and (tall>=2 or (anchor and tall>=1))
        return meaningful,anchor,median(cy[i] for i in near)
    def split(indices):
        for gap,y in sorted(cuts,reverse=True):
            upper=[i for i in indices if cy[i]<y]
            lower=[i for i in indices if cy[i]>=y]
            if min(len(upper),len(lower))<2:continue
            ok1,eq1,mid1=supports(upper,y)
            ok2,eq2,mid2=supports(lower,y)
            if not ok1 or not ok2 or mid2-mid1<1.35*unit:continue
            blank=min(boxes[i][1] for i in lower)-max(boxes[i][3] for i in upper)
            # Demand stronger evidence if descenders and superscripts overlap.
            if blank<.15*unit and not (eq1 and eq2):
                if gap<.9*unit or min(span(upper),span(lower))<3*unit:continue
            if blank<-.82*unit:continue
            if not (eq1 or eq2) and blank<.48*unit and gap<1.18*unit:continue
            if blank<.9*unit and not(eq1 and eq2):
                # Keep a short, vertically stacked limit or a large index attached.
                small,big=sorted((upper,lower),key=span)
                if span(small)<2.4*unit and span(small)<.45*span(big):continue
            return split(upper)+split(lower)
        return [indices]
    groups=split(ordered)
    if len(groups)==1:return original
    if len(groups)>16:raise ValueError('本次笔迹超过 16 行，请分段加入作业')
    bodyset=set(body)
    for i,(l,t,r,b) in enumerate(boxes):
        if i in bodyset:continue
        def distance(group):
            return min(max(0,a-r,l-d)**2+max(0,c-b,t-f)**2
                       for a,c,d,f in (boxes[j] for j in group if j in bodyset))
        closest=min(groups,key=distance)
        if distance(closest)<(1.5*unit)**2:closest.append(i)
    return [sorted(g) for g in groups]

def render_row(paths,widths,indices):
    from PIL import Image,ImageDraw
    im=Image.new('L',(1984,1024),255)
    draw=ImageDraw.Draw(im)
    for i in indices:
        w=max(1,round(widths[i]*2))
        points=[(int(2*x+32),int(2*y+32)) for x,y in paths[i]]
        draw.line(points,width=w,fill=36,joint='curve')
        for x,y in (points[0],points[-1]):
            draw.ellipse((x-w/2,y-w/2,x+w/2,y+w/2),fill=36)
    return im
