import sys,unittest,json,os
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/os.getenv('INK_RESOURCES','src')))
from rows import group_strokes
from recognize import recognize_payload
from unittest.mock import patch

def line(x,y,x1,y1):
    return [(x,y),(x1,y1)]

def eq(x,y):
    return [line(x,y-4,x+15,y-4),line(x,y+4,x+15,y+4)]

def letter(x,y):
    return [line(x,y-10,x+14,y+10),line(x+14,y-10,x,y+10)]

def expression(y):
    return letter(12,y)+eq(40,y)+letter(66,y)

def segment(paths):
    return group_strokes(paths,[3.15]*len(paths))

class RowsTest(unittest.TestCase):
    def test_three_equations_even_with_a_late_correction(self):
        paths=expression(55)+expression(100)+expression(150)
        paths.append(line(95,48,102,57))
        self.assertEqual(segment(paths),[list(range(6))+[18],list(range(6,12)),list(range(12,18))])
    def test_horizontal_bars_and_limit(self):
        f=letter(78,42)+[line(65,60,129,61)]+letter(70,80)+letter(101,80)
        self.assertEqual(len(segment(expression(60)+f)),1)
        self.assertEqual(len(segment(f)),1)
        limit=expression(80)+[line(5,110,18,103),line(5,103,18,110),line(20,106,31,106)]
        self.assertEqual(len(segment(limit)),1)
    def test_superscripts(self):
        forms=expression(100)+[line(27,78,34,85),line(81,112,89,122)]
        self.assertEqual(len(segment(forms)),1)
    def test_matrix_brackets_span_both_rows(self):
        m=expression(50)+expression(100)+[line(3,32,3,115),line(86,32,86,115)]
        self.assertEqual(len(segment(m)),1)
    def test_two_lines_without_equals(self):
        p=letter(20,20)+letter(72,20)+letter(20,68)+letter(72,68)
        self.assertEqual(len(segment(p)),2)
    def test_adjacent_descender_and_tall_numerator(self):
        p=expression(50)+[line(93,46,93,82)]
        q=expression(117)+[line(122,74,122,100),line(101,114,160,114)]+letter(120,137)
        self.assertEqual(segment(p+q),[list(range(len(p))),list(range(len(p),len(p)+len(q)))])
    def test_single_line_and_isolated_noise(self):
        self.assertEqual(len(segment(expression(65)+[[(107,183)]])),1)
    def test_row_order_and_one_inference_session(self):
        with patch('recognize.Engine') as cls:
            cls.return_value.run.side_effect=['x=1','y=2','z=3']
            data=json.dumps({'paths':expression(135)+expression(32)+expression(87)}).encode()
            self.assertEqual(recognize_payload(data,False),'x=1\ny=2\nz=3')
            self.assertEqual(cls.call_count,1)
            self.assertTrue(all(a.args[-1] is False for a in cls.return_value.run.call_args_list))
    def test_error_reports_line(self):
        with patch('recognize.Engine') as cls:
            cls.return_value.run.side_effect=['x=1',ValueError()]
            with self.assertRaisesRegex(ValueError,'第 2 行'):
                recognize_payload(json.dumps({'paths':expression(30)+expression(91)}).encode())
    def test_reject_bad_ink(self):
        for lines in [[],[[]],[[(-1,4)]], [[(16,481)]]]:
            with self.assertRaises(ValueError):segment(lines)
if __name__=='__main__':unittest.main()
