using System;
using System.Collections;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Ink;

namespace InkSuite {
    // Receive original vector strokes, including those normalized from a scratch selection.
    // Microsoft.Ink runs in an STA. Other editor features do not require the language pack.
    internal sealed class Handwriting {
        public string Text;
        public List<object> Spans = new List<object>();
        const int Units = 20;

        public static Task<Handwriting> Read(string paths) {
            var source = new TaskCompletionSource<Handwriting>();
            var thread = new Thread(() => {
                try { source.SetResult(Recognize(paths)); }
                catch (UserError ex) { source.SetException(ex); }
                catch (Exception) { source.SetException(new UserError("无法运行 Windows 中文手写识别。请检查简体中文手写语言包，或直接输入。")); }
            });
            thread.IsBackground = true;
            thread.SetApartmentState(ApartmentState.STA);
            thread.Start();
            return source.Task;
        }
        [MethodImpl(MethodImplOptions.NoInlining)]
        static Handwriting Recognize(string data) {
            var all = new Recognizers();
            Recognizer zh = null;
            foreach (Recognizer recognizer in all) {
                foreach (int language in recognizer.Languages)
                    if (language == 2052 || language == 4 || language == 4100) { zh = recognizer; break; }
                if (zh != null) break;
            }
            if (zh == null)
                throw new UserError("请在 Windows「设置 → 时间和语言 → 语言选项」安装简体中文手写功能，或直接输入中文。");
            var lines = (IList)Json.Parse(data)["paths"];
            if (lines.Count > 2500) throw new UserError("中文笔画过多，请分段识别。");
            using (var ink = new Ink())
            using (var context = zh.CreateRecognizerContext()) {
                int count = 0;
                foreach (IList path in lines) {
                    var points = new List<Point>(path.Count);
                    foreach (IList xy in path) {
                        double x = Convert.ToDouble(xy[0]), y = Convert.ToDouble(xy[1]);
                        if (x < 0 || x > 960 || y < 0 || y > 480 || ++count > 150000)
                            throw new UserError("请分段识别中文笔迹。");
                        var p = new Point((int)Math.Round(x * Units), (int)Math.Round(y * Units));
                        if (points.Count == 0 || p != points[points.Count - 1]) points.Add(p);
                    }
                    if (points.Count == 1) points.Add(new Point(points[0].X + 1, points[0].Y));
                    if (points.Count > 0) ink.CreateStroke(points.ToArray());
                }
                if (ink.Strokes.Count == 0) return new Handwriting { Text = "" };
                context.Strokes = ink.Strokes;
                RecognitionStatus status;
                var result = context.Recognize(out status);
                if (status != RecognitionStatus.NoError || result == null) return new Handwriting { Text = "" };
                var reading = new Handwriting { Text = result.TopString.Replace("\r", "").Trim() };
                foreach (Match word in Regex.Matches(result.TopString, @"[\u3400-\u9fff]{2,}")) {
                    int start = word.Index, length = word.Length;
                    try {
                        var strokes = result.TopAlternate.GetStrokesFromTextRange(ref start, ref length);
                        if (start != word.Index || length != word.Length || strokes.Count == 0) continue;
                        var r = strokes.GetBoundingBox();
                        double unit = Units;
                        reading.Spans.Add(new { word = word.Value,
                            box = new [] { r.Left / unit, r.Top / unit, r.Right / unit, r.Bottom / unit } });
                    } catch (ArgumentException) { /* Ambiguous segmentation stays with the formula model. */ }
                }
                return reading;
            }
        }
    }
}
