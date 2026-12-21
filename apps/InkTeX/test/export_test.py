import pathlib,sys,unittest,json
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'src'))
import export
class ExportTest(unittest.TestCase):
    def test_source(self):
        data=json.loads((root/'work/demo.json').read_text())['doc']
        src=export.document(data)
        self.assertEqual(src,(root/'test/example.tex').read_text())
        for fragment in [r'2026\_01',r'\begin{tikzpicture}',r'\begin{aligned}',r'\end{document}']:
            self.assertIn(fragment,src)
    def test_matrix(self):
        m=r'\begin{pmatrix}a&b\\c&d\end{pmatrix}'
        self.assertEqual(export.mathbody(m),m)
    def test_rejected(self):
        for s in [r'\input{notes}',r'\includegraphics{pic}', r'\end{document}',r'\begin{cases}x',r'\frac{1}{x',r'$x$']:
            with self.assertRaises(ValueError):
                export.mathbody(s)
    def test_figure(self):
        with self.assertRaises(ValueError):
            export.picture([[(0,0),(960,481)]])
if __name__=='__main__':
    unittest.main()
