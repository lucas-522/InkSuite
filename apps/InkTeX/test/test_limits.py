import sys, unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src'))
from limits import join_limits,normalize_math

def join(a,b,x=19,y=54):
    p=[[(20,10),(28,50)],[(35,24),(82,42)],[(x,y),(x+70,y+22)]]
    return join_limits([a,b],[[0,1],[2]],p,[2]*3)

class LimitTest(unittest.TestCase):
    def test_looped_l(self):
        for word in ('lim','1im',r'\ell im','l i m',r'\lim'):
            self.assertEqual(join(word,r'n\to\infty'),r'\lim_{n\to\infty}')
            self.assertEqual(normalize_math(word+r'_{x\rightarrow 0}'),r'\lim_{x\rightarrow 0}')
    def test_keep_operand(self):
        self.assertEqual(join(r'lim f(t)',r't\to 1'),r'\lim_{t\to 1}f(t)')
    def test_do_not_attach_unrelated_lines(self):
        for clause in ['a=b','x+y',r'n\to0=1',r'\to0',r'x\to',r'\text{a}\to b']:
            self.assertEqual(join('lim',clause),'lim\n'+clause)
        for attrs in [dict(y=120),dict(x=252)]:
            self.assertEqual(join('lim',r'x\to a',**attrs),'lim\n'+r'x\to a')
        self.assertEqual(join(r'\lim_{t\to1}',r'x\to0'),r'\lim_{t\to1}'+'\n'+r'x\to0')
    def test_literal_and_variables(self):
        for s in [r'\lim_{n\to1}',r'lim',r'\ell',r'\ell_{i}',r'clim_{t\to1}',r'\text{lim}',r'\limsup_{n\to0}']:
            self.assertEqual(normalize_math(s),s)
if __name__=='__main__':unittest.main()
