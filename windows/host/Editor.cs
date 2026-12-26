using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace InkSuite {
    using Map = Dictionary<string, object>;
    internal sealed class Editor : WebWindow {
        internal bool ScratchOpen { get; private set; }
        internal bool ActiveScratch { get { return ScratchOpen && Form.ActiveForm == this && Visible && WindowState != FormWindowState.Minimized; } }
        internal event Action<bool> Stroke;
        internal event Action<bool> ScratchVisibility;
        internal Action ShowTutor;
        readonly Worker local = new Worker("worker.py");
        static readonly string Draft = Path.Combine(Store.Root, "draft.json");
        static readonly string Scratch = Path.Combine(Store.Root, "scratch.json");
        bool launchBoard, full, closing, flushed, exporting;
        Rectangle normalBounds;
        FormWindowState normalState;
        internal Editor(bool board) : base("index.html", "InkTeX  ·  手写作业", "InkTeX") {
            launchBoard = board;
            var area = Screen.FromPoint(Cursor.Position).WorkingArea;
            float dpi;
            using (var g = Graphics.FromHwnd(IntPtr.Zero)) dpi = g.DpiX / 96f;
            MinimumSize = new Size(Math.Min((int)(880 * dpi), area.Width), Math.Min((int)(590 * dpi), area.Height));
            Size = new Size(Math.Min((int)(1440 * dpi), area.Width - 32), Math.Min((int)(960 * dpi), area.Height - 48));
            if (area.Width / dpi < 1350 || area.Height / dpi < 810 || Store.Settings.Flag("maximized"))
                WindowState = FormWindowState.Maximized;
            Deactivate += (s,e) => OnStroke(false);
            Resize += (s,e) => OnStroke(false);
        }
        public async void Board() {
            launchBoard = true;
            Raise();
            try {
                await Loaded.Task;
                if (!IsDisposed) await Core.ExecuteScriptAsync("window.openInkBoard()");
            } catch {}
        }
        void ToggleFullscreen() {
            if (!full) {
                normalState = WindowState;
                normalBounds = WindowState == FormWindowState.Normal ? Bounds : RestoreBounds;
                var target = Screen.FromControl(this).Bounds;
                WindowState = FormWindowState.Normal;
                FormBorderStyle = FormBorderStyle.None;
                Bounds = target;
            } else {
                FormBorderStyle = FormBorderStyle.Sizable;
                Bounds = normalBounds;
                WindowState = normalState;
            }
            full = !full;
        }
        void OnStroke(bool written) {
            if (Stroke != null) Stroke(written && ActiveScratch);
        }
        internal async Task<Map> Frame() {
            if (!ScratchOpen || !Visible || WindowState == FormWindowState.Minimized)
                throw new UserError("请按 Ctrl+D 打开草稿本，移到想让助教查看的位置。");
            var frame = Json.Parse(await Core.ExecuteScriptAsync("window.scratchPad.visibleInk()"));
            if (!ScratchOpen || frame == null || frame.Str("png") == "")
                throw new UserError("当前草稿视口没有可查看的笔迹，请先写几笔。");
            return frame;
        }
        internal async Task<string> Recognize(Map data) {
            var input = data.Str("multi", data.Str("png"));
            if (input.Length > 16000000) throw new UserError("笔迹过长，请分段识别。");
            List<object> han = null;
            if (data.Str("mode") == "text" || data.Flag("mixed")) {
                var result = await Handwriting.Read(input);
                if (data.Str("mode") == "text") {
                    if (result.Text.Length == 0) throw new UserError("没读出中文，请写大一点或直接输入。");
                    return result.Text;
                }
                han = result.Spans;
            }
            var value = await local.Send(new { op = "recognize", input, han, preferX = Store.Settings.Flag("preferX", true) });
            return value.Str("text");
        }
        protected override async Task<object> HandleRequest(string op, Map data) {
            switch (op) {
                case "viewGet":
                    string view = Store.Settings.Str("view", "paper");
                    return launchBoard ? (view == "day" || view == "paperDay" ? "day" : "board") : view;
                case "viewSet":
                    var v = data.Str("style");
                    if (v == "board" || v == "paper" || v == "day" || v == "paperDay") Store.Update("view", v);
                    break;
                case "penGet": return Store.Settings.Number("width", 1.9);
                case "penSet":
                    var size = data.Number("width");
                    if (size >= 0.6 && size <= 8) Store.Update("width", size);
                    break;
                case "preferences":
                    return new { preferX = Store.Settings.Flag("preferX", true),
                        pressure = Store.Settings.Flag("pressure"), touch = Store.Settings.Flag("touch", true),
                        version = Application.ProductVersion };
                case "preference":
                    var key = data.Str("key");
                    if (key == "preferX" || key == "pressure" || key == "touch") Store.Update(key, data.Flag("enabled"));
                    break;
                case "fullscreen": ToggleFullscreen(); break;
                case "tutor": if (ShowTutor != null) ShowTutor(); break;
                case "scratchBusy": OnStroke(false); break;
                case "scratchVisible":
                    ScratchOpen = data.Flag("open");
                    OnStroke(false);
                    if (ScratchVisibility != null) ScratchVisibility(ScratchOpen);
                    break;
                case "scratchSet":
                    OnStroke(false);
                    Store.Write(Scratch, data.Str("text"), true);
                    if (data.Flag("ink")) OnStroke(true);
                    break;
                case "scratchGet": return Store.ReadDraft(Scratch);
                case "save": Store.Write(Draft, data.Str("text"), true); break;
                case "restore": return Store.ReadDraft(Draft);
                case "backup": return Store.Recover(data.Flag("scratch") ? Scratch : Draft);
                case "copy":
                    if (data.Str("text").Length > 0) Clipboard.SetText(data.Str("text"));
                    break;
                case "load":
                    using (var open = new OpenFileDialog { Title = "打开 InkTeX 作业副本", Filter = "InkTeX 作业 (*.json)|*.json", RestoreDirectory = true }) {
                        if (open.ShowDialog(this) == DialogResult.OK) return Store.Read(open.FileName);
                    }
                    break;
                case "recognize": return await Recognize(data);
                case "export": return await Export(data);
                default: throw new UserError("此操作不可用。");
            }
            return "";
        }
        async Task<string> Export(Map data) {
            string format = data.Str("format");
            if (format != "tex" && format != "json" && format != "pdf") throw new UserError("未知文件类型。");
            using (var save = new SaveFileDialog {
                FileName = Store.SafeName(data.Str("name")) + "." + format, DefaultExt = format,
                Title = format == "json" ? "保存带笔迹的作业副本" : "导出作业",
                Filter = format.ToUpperInvariant() + " 文件 (*." + format + ")|*." + format,
                AddExtension = true, OverwritePrompt = true, RestoreDirectory = true
            }) {
                if (save.ShowDialog(this) != DialogResult.OK) return "";
                if (!Path.GetExtension(save.FileName).Equals("." + format, StringComparison.OrdinalIgnoreCase))
                    throw new UserError("请使用 ." + format + " 文件扩展名。");
                var path = save.FileName;
                if (path.StartsWith(Store.Root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                    throw new UserError("请选择应用数据目录以外的位置保存副本。");
                await ExportTo(format, data.Str("text"), path);
                return Path.GetFileName(path);
            }
        }
        internal async Task ExportTo(string format, string input, string path) {
            if (exporting) throw new UserError("请等待上一次导出完成。");
            exporting = true;
            try {
                if (format == "pdf") await Printer.Render(this, input, path);
                else if (format == "tex") Store.Write(path, (await local.Send(new { op = "tex", input })).Str("text"));
                else Store.Write(path, input);
            } finally { exporting = false; }
        }
        protected override async void OnFormClosing(FormClosingEventArgs e) {
            base.OnFormClosing(e);
            if (e.Cancel || e.CloseReason != CloseReason.UserClosing || flushed || !IsReady) return;
            e.Cancel = true;
            if (exporting) { Post(new { toast = "请等导出完成后关闭。" }); return; }
            if (closing) return;
            closing = true;
            bool ok = false;
            try {
                var result = Core.ExecuteScriptAsync("window.flushInk()");
                if (await Task.WhenAny(result, Task.Delay(2500)) == result) {
                    var state = Json.Parse(await result);
                    if (state != null && state.Str("draft") != "") {
                        Store.FlushDraft(Draft, state.Str("draft"));
                        Store.FlushDraft(Scratch, state.Str("scratch"));
                        ok = true;
                    }
                }
            } catch {}
            if (!ok && MessageBox.Show(this, "最后的修改可能没有保存。仍要退出吗？", "InkTeX",
                MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) {
                closing = false;
                return;
            }
            try { Store.Update("maximized", (full ? normalState : WindowState) == FormWindowState.Maximized); } catch {}
            flushed = true;
            BeginInvoke((Action)Close);
        }
        protected override void Dispose(bool disposing) {
            if (disposing) local.Dispose();
            base.Dispose(disposing);
        }
    }
}
