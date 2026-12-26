"""Local line-by-line ONNX inference. No network or external files from user input."""
import sys, os, re, json, base64, io
from pathlib import Path
root = Path(__file__).resolve().parent
deps = root if (root/'py').is_dir() else root.parents[2]/'.build'
sys.path.insert(0,str(deps/'py'))
import numpy as np
from PIL import Image, ImageOps
import onnxruntime as ort
model=deps/'model'
# The packaged interpreter runs isolated (-I), so resolve the helper next to this file.
sys.path.insert(0,str(root))
from bias import prefer
CHI_PENALTY=10.0

def prepare(im):
    im=im.convert('L')
    if im.width*im.height>8000000: raise ValueError('图像过大')
    a=np.asarray(im)
    bg=int(np.median(np.r_[a[0],a[-1],a[:,0],a[:,-1]]))
    if bg<128: im=ImageOps.invert(im);bg=255-bg
    box=im.point(lambda v:255 if v<bg-42 else 0).getbbox()
    if not box: raise ValueError('请先写下公式')
    x,y,r,b=box
    im=ImageOps.expand(im.crop(box),border=round(.10*min(r-x,b-y)+2),fill=bg)
    w,h=im.size
    s=min(1600/w,max(32/h,min((80000/(w*h))**.5,3)))
    im=im.resize((max(1,round(w*s)),max(1,round(h*s))),Image.Resampling.BILINEAR)
    im=ImageOps.expand(im,(0,0,-im.width%16,-im.height%16),fill=bg)
    return (np.asarray(im,dtype=np.float32)/np.float32(127.5)-1)[None,None,:,:]

def detokenize(tokens):
    result=bytearray()
    previous=''
    for tok in tokens:
        if tok=='<sp>':tok=' '
        if re.fullmatch(r'<0x[0-9a-fA-F]{2}>',tok): result.append(int(tok[3:5],16))
        else:
            if re.fullmatch(r'\\[a-zA-Z]+',previous) and re.match('[A-Za-z]',tok): result.extend(b' ')
            result.extend(tok.encode())
        previous=tok
    return result.decode('utf-8','replace').strip()

class Engine:
    def __init__(self):
        self.vocab=json.loads((model/'vocab.json').read_text(encoding='utf-8'))['tokens']
        self.chi=self.vocab.index(r'\chi')
        self.latin_x=self.vocab.index('x')
        opts=ort.SessionOptions()
        opts.intra_op_num_threads=4
        opts.inter_op_num_threads=1
        self.enc,self.dec=[ort.InferenceSession(str(model/(s+'.int8.onnx')),opts,providers=['CPUExecutionProvider']) for s in ['encoder','decoder']]
    def run(self,im,prefer_x=True):
        out=self.enc.run(None,{'img':prepare(im)})
        args={v.name:o for v,o in zip(self.enc.get_outputs(),out)}
        for i in self.dec.get_inputs():
            if i.name.startswith('past_'):args[i.name]=np.zeros((1,10,0,64),np.float32)
        seq=[]
        token=1
        for _ in range(384):
            args['ids']=np.array([[token]],dtype=np.int64)
            outputs=self.dec.run(None,args)
            scores=outputs[0][0,-1]
            token=int(scores.argmax())
            if token==2:break
            # Keep the model's own token for subsequent decoder steps. Only bias
            # the emitted symbol, leaving powers, subscripts and other tokens alone.
            emitted=token
            if prefer_x and token==self.chi:
                gap=float(scores[self.chi])-float(scores[self.latin_x])
                emitted=prefer(token,self.chi,self.latin_x,gap,CHI_PENALTY)
            seq.append(self.vocab[emitted])
            for v,o in zip(self.dec.get_outputs()[1:],outputs[1:]):
                args[v.name.replace('present_','past_')]=o
            if len(seq)>80 and any(seq[-k:]*6==seq[-k*6:] for k in range(1,12)):raise ValueError('识别出现重复，请把公式分短一些')
        else: raise ValueError('公式过长，请分行识别')
        ans=detokenize(seq)
        if not ans:raise ValueError('未能辨认，请重写或手动输入')
        return ans

def recognize_payload(data,prefer_x=True,engine_factory=None):
    make_engine = engine_factory or Engine
    from rows import group_strokes,render_row
    from limits import join_limits,normalize_math
    if len(data)>16000000:raise ValueError('笔迹太长，请分段识别')
    if data.startswith(b'{'):
        req=json.loads(data)
        paths=req['paths']
        # Keep the recognizer's stroke weight stable across visual pen sizes.
        widths=[3.15]*len(paths)
        groups=group_strokes(paths,widths) if req.get("autoRows",True) else [list(range(len(paths)))]
        if req.get("han"):
            from mixed import recognize_mixed
            engine=make_engine()
            return recognize_mixed(paths,widths,groups,req["han"],lambda ids:engine.run(render_row(paths,widths,ids),prefer_x))
        if len(groups)>1:
            engine=make_engine()
            rows=[]
            for i,group in enumerate(groups,1):
                try:
                    text=engine.run(render_row(paths,widths,group),prefer_x)
                except Exception as exc:
                    raise ValueError('第 %d 行识别失败，请检查笔迹或关闭自动分行重试'%i) from exc
                rows.append(text.replace('\n',' ').strip())
            return join_limits(rows,groups,paths,widths)
        data=req['png']
    im=Image.open(io.BytesIO(base64.b64decode(data,validate=True)),formats=['PNG'])
    return normalize_math(make_engine().run(im,prefer_x))

if __name__=='__main__':
    try:
        data=sys.stdin.buffer.read(16000001)
        print(json.dumps({'text':recognize_payload(data,prefer_x="--original-symbols" not in sys.argv[1:])}))
    except Exception as e:
        print(json.dumps({'error':str(e)[:250]}))
