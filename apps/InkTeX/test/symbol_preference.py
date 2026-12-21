"""Regression tests with generated pen strokes only, using the bundled math model."""
from pathlib import Path
import unittest,sys,os,base64,io,subprocess,json
base=Path(__file__).resolve().parents[1]
res=base/os.getenv('INK_RESOURCES','src')
sys.path.insert(0,str(res))
from recognize import Engine,Image,detokenize,CHI_PENALTY
from bias import prefer
from PIL import ImageDraw

def sample(style):
    im=Image.new('L',(560,235),255)
    d=ImageDraw.Draw(im)
    def pen(points):
        d.line([(x+74,y+46) for x,y in points],fill=18,width=6,joint='curve')
    if style=='curve':
        p=[(0,32),(38,5),(39,142),(72,113)]
        pen([tuple((1-t)**3*r+3*t*(1-t)**2*s+3*t*t*(1-t)*u+t**3*v for r,s,u,v in zip(*p)) for t in [i/50 for i in range(51)]])
        pen([(71,30),(1,119)])
        d.ellipse((154,123,186,170),outline=18,width=5)
    else:
        if style=='large':
            pen([(0,0),(70,90)]);pen([(73,-2),(1,92)])
        else:
            pen([(3,28),(56,90)]);pen([(58,28),(0,90)])
        d.line([(188,98),(254,97)],fill=18,width=6)
        d.line([(222,66),(221,132)],fill=18,width=6)
        d.line([(286,70),(310,48),(310,137)],fill=18,width=6)
    return im

class SymbolTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.e=Engine()
    def test_toggle_and_subscript(self):
        im=sample('curve')
        self.assertEqual(self.e.run(im,False),r'\chi_{0}')
        self.assertEqual(self.e.run(im),'x_{0}')
    def test_capital_and_lowercase(self):
        for style,goal in [('large','X+1'),('small','x+1')]:
            for flag in [True,False]:
                self.assertEqual(self.e.run(sample(style),flag),goal)
    def test_no_change_to_unrelated_tokens(self):
        c,x=self.e.chi,self.e.latin_x
        for i in range(len(self.e.vocab)):
            if i!=c:self.assertEqual(prefer(i,c,x,0,CHI_PENALTY),i)
        self.assertEqual(prefer(c,c,x,CHI_PENALTY+.01,CHI_PENALTY),c)
        self.assertEqual(detokenize([r'\sin','x','_', '0']),r'\sin x_0')
    def test_cli_matches_menu_flags(self):
        stream=io.BytesIO()
        sample('curve').save(stream,format='PNG')
        for flags,goal in [([],'x_{0}'),(['--original-symbols'],r'\chi_{0}')]:
            result=subprocess.check_output([sys.executable,'-I','-B',str(res/'recognize.py'),*flags],
                input=base64.b64encode(stream.getvalue()))
            self.assertEqual(json.loads(result)['text'],goal)

if __name__=='__main__':unittest.main()
