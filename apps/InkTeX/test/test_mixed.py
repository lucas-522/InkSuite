from pathlib import Path
import sys,unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src'))
from mixed import recognize_mixed

class MixedTest(unittest.TestCase):
    def test_local_words_separate_from_math(self):
        p=[[(x,20),(x+3,40)] for x in [10,20,70,80,90,125]]
        def read(group):
            return {(0,1):'y', (5,):'z'}[tuple(group)]
        s={'word':'极大值','box':[68,19,96,42]}
        self.assertEqual(recognize_mixed(p,[2]*6,[list(range(6))],[s,s],read),r'y\quad \text{极大值}\quad z')
    def test_separate_rows_and_plain_math(self):
        p=[[(x,y),(x+3,y+18)] for y in [20,70] for x in [10,20,30]]
        s={'word':'极小值','box':[8,68,36,98]}
        self.assertEqual(recognize_mixed(p,[2]*6,[[0,1,2],[3,4,5]],[s],lambda g:'x+1'),"x+1\n"+r'\text{极小值}')
    def test_non_word_ignored(self):
        for word in ('一','x','一二}'):
            s={'word':word,'box':[0,0,50,50]}
            self.assertEqual(recognize_mixed([[(22,30)]],[1],[[0]],[s],lambda g:'x'),'x')
