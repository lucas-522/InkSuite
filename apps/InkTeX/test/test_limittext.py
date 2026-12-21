import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
import unittest

from limittext import normalize_limit


class TestNormalizeLimit(unittest.TestCase):
    def test_basic_arrows_and_spaced_lim(self):
        cases = [
            (r"lim_{s\to0} a", r"\lim_{s\to0} a"),
            (r"lim_{n\rightarrow\infty} a_n", r"\lim_{n\rightarrow\infty} a_n"),
            (r"lim_{t \longrightarrow 0^+} g(t)", r"\lim_{t \longrightarrow 0^+} g(t)"),
            ("lim_{x→0} f(x)", r"\lim_{x→0} f(x)"),
            (r"l i m_{s\to0} a", r"\lim_{s\to0} a"),
            ("l  i\tm_{x→0} a", r"\lim_{x→0} a"),
            (r"li m_{x\to 0} a", r"\lim_{x\to 0} a"),
            (r"l im_{x\to 0} a", r"\lim_{x\to 0} a"),
            (r"lim _{x\to 0} a", r"\lim _{x\to 0} a"),
            (r"l i m _ {x\to 0} a", r"\lim _ {x\to 0} a"),
            (r"l i l i m_{x\to 0} x", r"l i \lim_{x\to 0} x"),
        ]
        for src, expected in cases:
            with self.subTest(src=src):
                self.assertEqual(normalize_limit(src), expected)

    def test_multiple_nested_and_math_delimiters(self):
        cases = [
            (
                r"lim_{x\to 0} f(x) + l i m_{y\rightarrow \infty} g(y) = lim_{z→1} h(z)",
                r"\lim_{x\to 0} f(x) + \lim_{y\rightarrow \infty} g(y) = \lim_{z→1} h(z)",
            ),
            (r"lim_{x\to 0}lim_{y\to 0} f(x,y)", r"\lim_{x\to 0}\lim_{y\to 0} f(x,y)"),
            (r"lim_{x \to {0^{+}}} f(x)", r"\lim_{x \to {0^{+}}} f(x)"),
            (
                r"lim_{\substack{x \to 0 \\ y \to 1}} f(x,y)",
                r"\lim_{\substack{x \to 0 \\ y \to 1}} f(x,y)",
            ),
            (
                r"lim_{x \in \{a, b\}, x \to a} f(x)",
                r"\lim_{x \in \{a, b\}, x \to a} f(x)",
            ),
            (
                r"lim_{x \to lim_{y \to 0} y} f(x)",
                r"\lim_{x \to \lim_{y \to 0} y} f(x)",
            ),
            (r"a \\lim_{x\to 0} x", r"a \\\lim_{x\to 0} x"),
            (r"\[lim_{x\to 0} x\]", r"\[\lim_{x\to 0} x\]"),
            (
                r"\begin{align}lim_{x\to 0} x\end{align}",
                r"\begin{align}\lim_{x\to 0} x\end{align}",
            ),
            (
                r"\% lim_{x\to 0} x % lim_{y\to 0} y",
                r"\% \lim_{x\to 0} x % lim_{y\to 0} y",
            ),
        ]
        for src, expected in cases:
            with self.subTest(src=src):
                self.assertEqual(normalize_limit(src), expected)

    def test_skip_text_environments_and_keep_outside(self):
        cases = [
            (
                r"\text{For } lim_{x\to 0} x \text{ (not lim_{x\to 0})}",
                r"\text{For } \lim_{x\to 0} x \text{ (not lim_{x\to 0})}",
            ),
            (
                r"\text{nested {a} and \} lim_{x\to 0}} + lim_{x\to 0} x",
                r"\text{nested {a} and \} lim_{x\to 0}} + \lim_{x\to 0} x",
            ),
            (
                r"\verb|lim_{x\to 0}| + lim_{x\to 0} x",
                r"\verb|lim_{x\to 0}| + \lim_{x\to 0} x",
            ),
            (
                r"\begin{verbatim}lim_{x\to 0}\end{verbatim} + lim_{x\to 0} x",
                r"\begin{verbatim}lim_{x\to 0}\end{verbatim} + \lim_{x\to 0} x",
            ),
            (
                r"\begin{text}lim_{x\to 0}\end{text} + lim_{x\to 0} x",
                r"\begin{text}lim_{x\to 0}\end{text} + \lim_{x\to 0} x",
            ),
            (
                r"\makebox[2cm][c]{lim_{x\to 0}} + lim_{x\to 0} x",
                r"\makebox[2cm][c]{lim_{x\to 0}} + \lim_{x\to 0} x",
            ),
            (
                r"\href{https://example.com}{lim_{x\to 0}} + lim_{x\to 0} x",
                r"\href{https://example.com}{lim_{x\to 0}} + \lim_{x\to 0} x",
            ),
        ]
        for src, expected in cases:
            with self.subTest(src=src):
                self.assertEqual(normalize_limit(src), expected)

    def test_unchanged_cases(self):
        unchanged = [
            "",
            "   ",
            "\\",
            r"\lim_{s\to0} a",
            r"\limsup_{x\to 0} a",
            r"\liminf_{x\to 0} a",
            r"\customlim_{x\to 0} a",
            r"\l i m_{x\to 0} a",
            r"\operatorname{lim}_{x\to 0} a",
            r"\mathrm{lim}_{x\to 0} a",
            r"a \\\lim_{x\to 0} x",
            r"xlim_{x\to 0} a",
            r"my_lim_{x\to 0} a",
            r"x1lim_{x\to 0} a",
            r"lim1_{x\to 0} a",
            r"limit_{x\to 0} a",
            r"Lim_{x\to 0} a",
            r"LIM_{x\to 0} a",
            r"al i m_{x\to 0} a",
            r"lim",
            r"l i m",
            r"lim f(x)",
            r"lim_x f(x)",
            r"lim_{i} x_i",
            r"lim_{n=1}^{\infty} a_n",
            r"lim_{} a",
            r"lim_{x to 0} a",
            r"lim_{x -> 0} a",
            r"lim_{x \top 0} a",
            r"lim_{x \mapsto 0} a",
            r"lim_{x \leftrightarrow 0} a",
            r"lim_{x \Rightarrow 0} a",
            r"lim_{x \\to 0} a",
            r"lim_{\text{x \to 0}} a",
            "lim_{\\text{x → 0}} a",
            r"\text{lim_{x\to 0}}",
            r"\textrm{lim_{x\to 0}}",
            r"\textbf{lim_{x\to 0}}",
            r"\textit{lim_{x\to 0}}",
            r"\texttt{lim_{x\to 0}}",
            r"\mbox{lim_{x\to 0}}",
            r"\hbox{lim_{x\to 0}}",
            r"lim_{x\to 0",
            r"lim_{{x\to 0}",
            r"\text{lim_{x\to 0",
            r"\verb|lim_{x\to 0",
            r"\begin{verbatim}lim_{x\to 0",
        ]
        for src in unchanged:
            with self.subTest(src=src):
                self.assertEqual(normalize_limit(src), src)

    def test_trailing_backslash_and_idempotence(self):
        self.assertEqual(
            normalize_limit(r"lim_{x\to 0} " + "\\"),
            r"\lim_{x\to 0} " + "\\",
        )
        samples = [
            r"lim_{s\to0} a",
            r"l i m_{x\rightarrow\infty} f(x) + \lim_{y\to 0} g(y)",
            r"lim_{x \to lim_{y \to 0} y} f(x)",
            r"a \\lim_{x\to 0} x",
            r"\text{lim_{x\to 0}} + lim_{x→0} f(x)",
            r"lim_{\substack{x\to 0 \\ y\to 1}} h(x,y)",
        ]
        for s in samples:
            with self.subTest(sample=s):
                once = normalize_limit(s)
                self.assertEqual(normalize_limit(once), once)

    def test_invalid_input_type(self):
        for bad in (None, 123, b"lim_{x\\to 0}"):
            with self.subTest(bad=bad):
                with self.assertRaises(TypeError):
                    normalize_limit(bad)


if __name__ == "__main__":
    unittest.main()
