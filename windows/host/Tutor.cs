using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string, object>;

    // A new, foreground scratch stroke is the only event that starts the timer.
    internal class ReviewGate {
        public int Remaining { get; private set; }
        public bool Enabled { get { return Remaining > 0; } }
        public int Revision { get; private set; }
        double due = double.PositiveInfinity, earliest;
        public void Begin() { Cancel(); Remaining = 12; }
        public void End() { Remaining = 0; Cancel(); }
        public void Cancel() { Revision++; due = double.PositiveInfinity; }
        public void Ink(bool active, double now) { Cancel(); if (Enabled && active) due = now + 3.6; }
        public bool Ready(double now) { return Enabled && now >= due && now >= earliest; }
        public void Sent(double now, bool automatic) {
            Cancel(); earliest = now + 15;
            if (automatic && Enabled) Remaining--;
        }
    }

    internal sealed class Tutor : WebWindow {
        readonly Func<Editor> editor;
        readonly Action toScratch;
        readonly ReviewGate gate = new ReviewGate();
        readonly Timer poll = new Timer { Interval = 400 };
        readonly Stopwatch clock = Stopwatch.StartNew();
        readonly Worker ai = new Worker(@"tutor\ai_worker.py", true);
        bool busy, loggingIn;
        string lastPng;
        double lastAt = -1;
        string Mode { get { return Store.Settings.Str("mode", "local"); } }
        string Model { get { return Store.Settings.Str("model", "gpt-5.4-mini"); } }
        string HistoryPath { get { return Path.Combine(Store.Tutor, "notes.json"); } }
        string Codex { get { return Path.Combine(Store.Res, @"tutor\codex\bin\codex.exe"); } }
        double Now { get { return clock.Elapsed.TotalSeconds; } }
        DateTime modified = DateTime.MinValue;
        bool online;
        public Tutor(Func<Editor> current, Action openScratch) : base("tutor.html", "InkTutor  ·  数学助教", "InkTutor") {
            editor = current; toScratch = openScratch;
            TopMost = true;
            BackColor = Web.DefaultBackgroundColor = Color.FromArgb(16, 39, 37);
            float dpi;
            using (var g = Graphics.FromHwnd(IntPtr.Zero)) dpi = g.DpiX / 96f;
            var area = Screen.FromPoint(Cursor.Position).WorkingArea;
            StartPosition = FormStartPosition.Manual;
            MinimumSize = new Size((int)(338*dpi), (int)(315*dpi));
            Size = new Size((int)(395*dpi), Math.Min(area.Height-32, (int)(493*dpi)));
            Location = new Point(area.Right - Width - 24, area.Bottom - Height - 30);
            poll.Tick += Tick;
            poll.Start();
        }
        object State() {
            return new { mode = Mode, model = Model, configured = Store.Settings.Flag("tutorSetup"),
                hasKey = Store.Settings.Str("protectedKey") != "", pinned = TopMost, busy,
                automatic = gate.Enabled, remaining = gate.Remaining, online, loggingIn,
                scratch = editor() != null && editor().ScratchOpen };
        }
        void Update(string feedback = "") {
            if (IsReady && !IsDisposed) Post(new { update = new { state = State(), feedback } });
        }
        public void Ink(bool written) { gate.Ink(written, Now); }
        public void Visibility(bool open) {
            bool wasAuto = gate.Enabled;
            if (!open) { gate.End(); lastPng = null; }
            Update(!open && wasAuto ? "草稿本已关闭，自动点评已停止。" : "");
        }
        async void Tick(object sender, EventArgs e) {
            if (IsDisposed || !IsReady) return;
            var seen = File.GetLastWriteTimeUtc(HistoryPath);
            if (modified != seen) {
                try {
                    var raw = Store.Read(HistoryPath, 4000000);
                    Post(new { update = new { history = raw } });
                    modified = seen;
                } catch (IOException) {} catch (Exception) { modified = seen; Update("历史记录读取失败。"); }
            }
            bool alive = DateTime.UtcNow.Subtract(File.GetLastWriteTimeUtc(Path.Combine(Store.Tutor, "pulse"))).TotalSeconds < 45;
            if (alive != online) { online = alive; Update(); }
            if (lastPng != null && Now - lastAt >= 0.5) lastPng = null;
            if (busy || !gate.Ready(Now)) return;
            if (editor() == null || !editor().ActiveScratch || Mode == "local") { gate.Cancel(); return; }
            try { await Ask("", true, true); }
            catch (Exception ex) { gate.End(); Update(Store.Error(ex) + " 自动点评已停止。"); }
        }
        static string Reveal() {
            try {
                return Store.Utf8.GetString(ProtectedData.Unprotect(
                    Convert.FromBase64String(Store.Settings.Str("protectedKey")), null, DataProtectionScope.CurrentUser));
            } catch { throw new UserError("无法读取 API Key，请在 AI 设置中重新保存。"); }
        }
        static void Configure(Map data) {
            var mode = data.Str("mode");
            if (mode != "local" && mode != "subscription" && mode != "api") throw new UserError("请选择接入方式。");
            var prefs = new Map(Store.Settings);
            if (data.Flag("remove")) prefs.Remove("protectedKey");
            var key = data.Str("key").Trim();
            if (mode == "api") {
                var model = data.Str("model").Trim();
                if (!Regex.IsMatch(model, @"\A[a-zA-Z0-9_.:-]{1,120}\z")) throw new UserError("请检查模型名称。");
                prefs["model"] = model;
                if (key.Length > 0 && !data.Flag("remove")) {
                    if (!Regex.IsMatch(key, @"\A[!-~]{8,512}\z")) throw new UserError("请检查 API Key。");
                    prefs["protectedKey"] = Convert.ToBase64String(ProtectedData.Protect(
                        Store.Utf8.GetBytes(key), null, DataProtectionScope.CurrentUser));
                }
                if (prefs.Str("protectedKey") == "") throw new UserError("请填写 API Key，或改选「仅本机」后删除。");
            }
            prefs["mode"] = mode;
            prefs["tutorSetup"] = true;
            Store.Write(Path.Combine(Store.Root, "settings.json"), Json.Encode(prefs));
            Store.Settings = prefs;
        }
        async Task<string> Login(bool launch) {
            if (loggingIn || busy) throw new UserError("正在处理上一条请求。");
            loggingIn = true; Update();
            try {
                var psi = new ProcessStartInfo(Codex, launch ? "login" : "login status") {
                    WorkingDirectory = Path.GetTempPath(), CreateNoWindow = true, UseShellExecute = false,
                    RedirectStandardError = true, RedirectStandardOutput = true, RedirectStandardInput = true
                };
                foreach (var name in new[] { "CODEX_HOME", "OPENAI_API_KEY", "CODEX_API_KEY" })
                    psi.EnvironmentVariables.Remove(name);
                using (var p = Process.Start(psi)) {
                    p.StandardInput.Close();
                    var stdout = p.StandardOutput.ReadToEndAsync();
                    var stderr = p.StandardError.ReadToEndAsync();
                    if (!await Task.Run(() => p.WaitForExit(launch ? 180000 : 12000))) {
                        p.Kill();
                        throw new UserError("登录超时，请重试。");
                    }
                    var text = (await stdout) + (await stderr);
                    if (!launch) return p.ExitCode == 0 && text.Contains("Logged in using ChatGPT") ?
                        "已使用 ChatGPT 登录。" : "未检测到 ChatGPT 订阅登录。";
                    return p.ExitCode == 0 ? "登录已完成，请检查状态。" : "登录未完成，请重新尝试。";
                }
            } finally { loggingIn = false; Update(); }
        }
        internal async Task<string> Ask(string text, bool look, bool automatic = false) {
            if (busy || loggingIn) throw new UserError("正在处理上一条请求。");
            if (!look && (text.Trim() == "" || text.Length > 3500)) throw new UserError("请输入 1 至 3500 字的问题。");
            busy = true; Update();
            int revision = gate.Revision;
            try {
                string png = "";
                if (look) {
                    var current = editor();
                    if (current == null) throw new UserError("请先打开 InkTeX 草稿本。");
                    var frame = await current.Frame();
                    if (IsDisposed || editor() != current || !current.ScratchOpen) return "";
                    if (automatic && (!gate.Ready(Now) || revision != gate.Revision || !current.ActiveScratch || !frame.Flag("latest"))) {
                        if (revision == gate.Revision) gate.Cancel();
                        return "";
                    }
                    png = frame.Str("png");
                    if (lastPng == png && Now - lastAt < 0.5) return "刚刚已查看同一画面。";
                    lastPng = png; lastAt = Now;
                    gate.Sent(Now, automatic);
                }
                if (Mode == "local") {
                    if (automatic) throw new UserError("本机队列不自动发送。");
                    var id = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() + "-" + Guid.NewGuid().ToString("N").Substring(0,8).ToUpperInvariant();
                    if (look) {
                        string path = Path.Combine(Store.Tutor, "reviews", "look-" + id);
                        Store.Write(path + ".png", Convert.FromBase64String(png));
                    } else Store.Write(Path.Combine(Store.Tutor, "questions", "q-" + id + ".txt"), text.Trim());
                    return "已加入本机队列，等待本地辅导程序回复。";
                }
                var req = new Map { { "mode", Mode }, { "automatic", automatic } };
                if (look) req["png"] = png; else req["text"] = text.Trim();
                if (Mode == "api") { req["key"] = Reveal(); req["model"] = Model; }
                var result = await ai.Send(req);
                return result.Flag("quiet") ? "" : "收到新回复。";
            } catch {
                gate.End(); lastPng = null;
                throw;
            } finally { busy = false; Update(); }
        }
        protected override async Task<object> HandleRequest(string op, Map data) {
            switch (op) {
                case "status": return State();
                case "pin": TopMost = !TopMost; Update(); break;
                case "scratch": toScratch(); break;
                case "settings": gate.End(); Update(); break;
                case "configure":
                    if (busy || loggingIn) throw new UserError("请等待当前操作结束。");
                    gate.End(); lastPng = null; Configure(data); Update("已保存接入方式。"); break;
                case "login": return await Login(data.Flag("launch"));
                case "ask": return await Ask(data.Str("text"), false);
                case "look": return await Ask("", true);
                case "stop": gate.End(); Update("自动点评已停止，已发送的请求仍会返回。"); break;
                case "start":
                    if (!data.Flag("confirmed") || busy || Mode == "local") throw new UserError("请先选择在线接入方式并确认。");
                    if (editor() == null || !editor().ScratchOpen) throw new UserError("请先打开草稿本。");
                    gate.Begin(); Update("自动点评已开启，回到草稿本写下新笔迹后生效。"); break;
                default: throw new UserError("不支持的请求。");
            }
            return "";
        }
        protected override void Dispose(bool disposing) {
            if (disposing) { gate.End(); poll.Dispose(); ai.Dispose(); lastPng = null; }
            base.Dispose(disposing);
        }
    }
}
