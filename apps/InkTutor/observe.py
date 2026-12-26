"""Read only the most recent handwritten area of the InkTeX scratch document and the tutor inbox."""
import json,time,sys,hashlib,io,base64
from history import _atomic_write_text
from pathlib import Path
from bridge import check,ping,p
src=Path.home()/'Library/Application Support/InkSuite/scratch.json'
last=p/'.ink-state'
def snapshot():
 raw=src.read_bytes()
 strokes=[s for s in json.loads(raw)['strokes'] if s.get('p')]
 return hashlib.sha256(json.dumps(strokes,sort_keys=True).encode()).hexdigest(),strokes,hashlib.sha256(raw).hexdigest()
def render(strokes):
 from PIL import Image,ImageDraw
 x,y=strokes[-1]['p'][-1]
 x1=-115 if 0<=x<1550 else x-1240
 def nearby(p):
  return x1<=p[0]<=x1+1840 and y-780<=p[1]<=y+235
 strokes=[s for s in strokes if any(nearby(pt) for pt in s['p'])]
 pts=[pt for s in strokes for pt in s['p'] if nearby(pt)]
 if not pts:return
 lo=min(p[0] for p in pts)-20;hi=max(p[0] for p in pts)+20
 top=min(p[1] for p in pts)-24;bottom=max(p[1] for p in pts)+24
 k=min(1.12,1180/(hi-lo),680/(bottom-top))
 im=Image.new('L',(round((hi-lo)*k),round((bottom-top)*k)),255)
 draw=ImageDraw.Draw(im)
 for s in strokes:
  pp=[(round((p[0]-lo)*k),round((p[1]-top)*k)) for p in s['p']]
  draw.line(pp+pp[-1:],fill=0,width=max(2,round(s.get('w',2)*k)),joint='curve')
  if len(pp)==1:draw.point(pp[0],fill=0)
 buf=io.BytesIO();im.save(buf,format="PNG")
 print("INK_PNG",base64.b64encode(buf.getvalue()).decode())

def deliver_look(request, force=False):
    ident = request['id']
    image = p/'reviews'/(ident+'.png')
    try:
        stamp = image.with_suffix('.stamp').read_text()
        sig, _, current = snapshot()
        if stamp == current:
            # Do not trigger another automatic review of the exact ink just requested.
            last.write_text(sig)
    except (OSError, ValueError, KeyError):
        pass  # A saved look remains usable even after the draft was moved or closed.
    reused = request['reuse_auto'] and not force
    if reused:
        print('已合并本次手动查看与 0.5 秒内的自动查看，沿用上一张图。若上张图不够，执行 python3 observe.py 0 --force 取本次画布。')
    print('手动查看。请先读图，再单独回复。若无需点评，执行 python3 bridge.py ok '+ident+
          ' 。有点评或看不清，用 python3 bridge.py send "标题" '+ident+' 从标准输入发送正文。')
    if not reused:
        print('INK_PNG',base64.b64encode(image.read_bytes()).decode())


def run():
    ping()
    end = time.monotonic()+float(sys.argv[1])
    s = last.read_text() if last.exists() else ''
    force = '--force' in sys.argv[2:]
    manual = '--manual' in sys.argv[2:]
    candidate = None
    while True:
        q = check()
        if q and q[0].get('type')=='look':
            print(json.dumps(q[:1],ensure_ascii=False))
            try:
                deliver_look(q[0], force)
            except FileNotFoundError:
                continue
            break
        if q:
            print(json.dumps(q,ensure_ascii=False))
        # A text question in manual mode must never sample the sketch.
        if manual and not force:
            if q:
                break
            if time.monotonic()>=end:
                break
            time.sleep(.25)
            continue
        try:
            m = src.stat().st_mtime_ns
            if candidate != m:
                sig,strokes,source = snapshot()
                candidate = m
            if (sig!=s or force) and (force or time.time()-m/1e9>3.6 or time.monotonic()>=end or q):
                if any(item.get('type') == 'look' for item in check()[:1]):
                    continue
                print('笔迹',len(strokes))
                if strokes:
                    render(strokes)
                    if not q and not force:
                        _atomic_write_text(p/'.ink-auto',json.dumps({'ms':int(time.time()*1000), 'source':source}))
                last.write_text(sig)
                break
        except (FileNotFoundError,json.JSONDecodeError):
            candidate = None
        if q or time.monotonic()>=end:
            break
        time.sleep(.45)
    ping()


if __name__=='__main__':
    run()
