from pathlib import Path
import sys,time,io,base64
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src'))
from recognize import Engine,Image
from PIL import ImageDraw
start=time.monotonic()
e=Engine()
print('ready',time.monotonic()-start)
def sample(name,lines):
    im=Image.new('L',(720,300),255);d=ImageDraw.Draw(im)
    for line in lines:d.line(line,fill=18,width=5,joint='curve')
    im.save('work/'+name+'.png')
    start=time.monotonic()
    print(name,e.run(im),time.monotonic()-start)
sample('frac',[[(100,70),(118,57),(116,112)],[(66,137),(173,135)],[(90,162),(136,218)],[(140,155),(94,222)]])
sample('sum',[[(70,122),(124,189)],[(124,119),(65,191)],[(163,151),(225,149)],[(195,113),(193,185)],[(257,138),(280,117),(278,188)]])
