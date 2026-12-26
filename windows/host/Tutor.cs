using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string,object>;

    internal sealed class Tutor : WebWindow {
        readonly Func<Editor> editor;
        readonly Action toScratch;
        readonly Timer poll = new Timer { Interval = 400 };
        readonly Stopwatch clock = Stopwatch.StartNew();
        readonly Worker ai = new Worker(@"tutor\ai_worker.py", true);
        readonly Providers providers = new Providers();
        readonly LocalBridge route = new LocalBridge();
        readonly string session = Guid.NewGuid().ToString("N");
        Activity activity;
        Notebook book;
        ReviewGate gate;
        bool busy, loggingIn, capturing, online, canVote, backupAvailable, previewed, manualReceipt, autoInFlight;
        string lastPng, previousFolder, previousGeneration;
        double lastAt = -1;
        int captureGeneration;
        DateTime modified = DateTime.MinValue;
        string Mode { get { return route.General ? providers.Mode : "local"; } }
        bool Cloud { get { return route.General && Mode != "local" && Mode != "desktop"; } }
        string Codex { get { return Path.Combine(Store.Res, @"tutor\codex\bin\codex.exe"); } }
        double Now { get { return clock.Elapsed.TotalSeconds; } }
        sealed class Request {
            public string Text, Png, Source;
            public int Epoch;
            public bool Automatic;
            public TaskCompletionSource<string> Completion = new TaskCompletionSource<string>();
        }
        Request queued;
        public Tutor(Func<Editor> current, Action openScratch) : base("tutor.html", "InkTutor  ·  数学助教", "InkTutor") {
            editor = current; toScratch = openScratch;
            TopMost = true;
            BackColor = Web.DefaultBackgroundColor = Color.FromArgb(16, 39, 37);
            float dpi;
            using (var g = Graphics.FromHwnd(IntPtr.Zero)) dpi = g.DpiX / 96f;
            var area = Screen.FromPoint(Cursor.Position).WorkingArea;
            StartPosition = FormStartPosition.Manual;
            MinimumSize = new Size((int)(355*dpi), (int)(365*dpi));
            Size = new Size((int)(425*dpi), Math.Min(area.Height-32, (int)(608*dpi)));
            Location = new Point(area.Right - Width - 24, Math.Max(area.Top,area.Bottom - Height - 30));
            ResetRoute();
            poll.Tick += Tick;
            poll.Start();
        }
        object State() {
            var item = book.Current;
            return new { mode = Mode, services = providers.PublicSettings(),
                configured = Store.Settings.Flag("tutorSetup") && !providers.NeedsPair,
                needsPair = providers.NeedsPair, pinned = TopMost, busy, capturing, queued = queued != null,
                automatic = gate.Enabled, remaining = activity.Remaining(Activity.Now), policy = activity.Mode,
                canVote, backupAvailable, online, loggingIn, route = route.View(),
                attached = item == null ? "" : item.title, scratch = editor() != null && editor().ScratchOpen };
        }
        void Update(string feedback = "") {
            if (IsReady && !IsDisposed && !Disposing) Post(new { update = new { state = State(), feedback } });
        }
        void CancelQueued(bool onlyImage = false) {
            if (queued == null || (onlyImage && queued.Png == "")) return;
            var item = queued; queued = null;
            item.Completion.TrySetException(new UserError("待发请求已取消，未补发。"));
        }
        void StopAuto() {
            if (gate != null) gate.End();
            LocalBridge.Withdraw(previousFolder,previousGeneration);
        }
        void ResetRoute() {
            StopAuto(); CancelQueued(); captureGeneration++;
            previousFolder = route.Folder; previousGeneration = route.Generation;
            previewed = backupAvailable = online = canVote = false;
            lastPng = null;
            modified = DateTime.MinValue;
            string folder = route.Folder;
            activity = new Activity(folder);
            book = new Notebook(folder);
            gate = new ReviewGate(activity);
            Text = "InkTutor  ·  " + route.Title;
            if (IsReady && !IsDisposed) Post(new { update = new { state = State(), history = "", reset = true } });
        }
        void SyncRoute() { if (route.Sync()) ResetRoute(); }
        void Ensure(int epoch) {
            SyncRoute();
            if (epoch != route.Epoch || route.Target == null || IsDisposed)
                throw new UserError("请先确认接收问题的对话。");
        }
        public void Ink(bool written) {
            if (gate.Enabled && route.Private) LocalBridge.Withdraw(previousFolder,previousGeneration);
            gate.Ink(written,Activity.Now, editor() == null ? "normal" : editor().Signal);
        }
        public void Visibility(bool open) {
            bool wasAuto = gate.Enabled;
            if (!open) { StopAuto(); lastPng = null; CancelQueued(true); captureGeneration++; }
            Update(!open && wasAuto ? "草稿本已关闭或替换，自动点评已停止。" : "");
        }
        void RefreshHistory() {
            if (route.Folder == null) return;
            string path = Path.Combine(route.Folder, "notes.json");
            var seen = File.GetLastWriteTimeUtc(path);
            if (modified != seen) {
                try {
                    var raw = Store.Read(path, 4000000);
                    Post(new { update = new { history = raw } });
                    modified = seen;
                } catch (IOException) {} catch (Exception) { modified = seen; Update("历史记录读取失败。"); }
            }
            bool alive = route.Private ? route.Bound :
                DateTime.UtcNow.Subtract(File.GetLastWriteTimeUtc(Path.Combine(route.Folder, "pulse"))).TotalSeconds < 45;
            if (alive != online) { online = alive; Update(); }
        }
        async void Tick(object sender, EventArgs e) {
            if (IsDisposed || !IsReady || Disposing) return;
            try {
                SyncRoute();
                if (route.Target == null) return;
                if (route.Private && route.Consume(book,activity)) { canVote = true; Update(); }
                RefreshHistory();
                if (lastPng != null && Now - lastAt >= 0.5) lastPng = null;
                if (!gate.Enabled) return;
                if (activity.Remaining(Activity.Now) == 0) { gate.End(); Update("本小时自动点评已用完或不可用。"); return; }
                if (busy || capturing || loggingIn || !gate.Ready(Activity.Now)) return;
                if (editor() == null || !editor().ActiveScratch || (!Cloud && !route.AllowsAuto)) { gate.Cancel(); return; }
                await Ask("", true, true);
            } catch (Exception ex) { StopAuto(); Update(Store.Error(ex) + " 请核对当前对话和用量。"); }
        }
        async Task<string> Login(bool launch) {
            if (loggingIn || busy) throw new UserError("正在处理上一条请求。");
#if TEST
            await Task.Yield();
            return "未检测到 ChatGPT 订阅登录。";
#else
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
#endif
        }
        internal async Task<string> Ask(string text, bool look, bool automatic = false) {
            int epoch = route.Epoch, revision = gate.Revision, generation = captureGeneration;
            Ensure(epoch);
            if (loggingIn || capturing || queued != null || (busy && automatic)) throw new UserError("请等待上一条请求完成。");
            text = text.Trim();
            if (!look && (text == "" || text.Length > 3500)) throw new UserError("请输入 1 至 3500 字的问题。");
            if (Cloud && providers.NeedsPair) throw new UserError("请先在 AI 设置中重新配对。");
            var item = new Request { Text = look ? "" : text, Png = "", Automatic = automatic, Epoch = epoch };
            if (look) {
                var current = editor();
                if (current == null) throw new UserError("请先打开 InkTeX 草稿本。");
                capturing = true; Update();
                try {
                    var frame = await current.Frame(automatic && route.Private, Mode == "local");
                    Ensure(epoch);
                    if (generation != captureGeneration || editor() != current || !current.ScratchOpen) return "已取消本次看图。";
                    if (automatic && (revision != gate.Revision || !gate.Ready(Activity.Now) || !current.ActiveScratch || !frame.Flag("latest") || !frame.Flag("saved") || (route.Private && frame.Str("source") == ""))) {
                        if (revision == gate.Revision) gate.Cancel();
                        return "";
                    }
                    item.Png = frame.Str("png"); item.Source = frame.Str("source");
                    if (route.Enabled && route.General && Mode != "local" && !previewed && !automatic) {
                        if (!Handoff.Confirm(this, item.Png)) return "看图已取消。";
                        Ensure(epoch);
                        if (generation != captureGeneration || current != editor() || !current.ScratchOpen) return "已取消本次看图。";
                        previewed = true;
                    }
                    if (lastPng == item.Png && Now-lastAt < 0.5) {
                        if (autoInFlight) manualReceipt = true;
                        return "刚刚已查看同一画面。";
                    }
                    lastPng = item.Png; lastAt = Now;
                } finally { capturing = false; Update(); }
            }
            // One manual item can wait. It retains the frame that was visible at click time.
            if (busy) {
                queued = item; Update("已排队，上一条完成后再发送。");
                return await item.Completion.Task;
            }
            return await Deliver(item);
        }
        async Task<string> Deliver(Request item) {
            Ensure(item.Epoch);
            busy = true; backupAvailable = false; autoInFlight = item.Automatic; manualReceipt = false;
            Update();
            bool success = false;
            try {
                string message;
                using (route.Lease(item.Epoch, Mode != "local")) {
                    if (Mode == "desktop") {
                        if (item.Automatic) throw new UserError("Gemini 桌面应用只支持手动交接。");
                        Handoff.ShowDesktop(this,item.Text,item.Png);
                        message = "请在 Gemini 确认发送和查看回复。";
                    } else if (Mode == "local") {
                        if (item.Automatic) {
                            if (!route.AllowsAuto) throw new UserError("本机队列只支持手动查看。");
                            if (route.HasCandidate()) return "";
                            if (!activity.Reserve(true,Activity.Now)) throw new UserError("本小时自动点评已用完或不可用。");
                            route.Candidate(session,item.Source,item.Png,book.Current);
                            gate.Cancel(); message = "已暂存本轮新增笔迹，等待当前对话接收。";
                        } else {
                            if (route.Private) {
                                LocalBridge.Withdraw(route.Folder,route.Generation);
                                activity.Reserve(false,Activity.Now); gate.Cancel();
                            }
                            route.Enqueue(item.Text,item.Png,item.Source,book.Current);
                            message = route.Private ? "已暂存到「" + route.Title + "」。" : "已加入本机队列，等待本地辅导程序回复。";
                        }
                    } else {
                        message = await SendOnline(item);
                    }
                }
                success = true;
                return message;
            } catch {
                if (item.Epoch == route.Epoch) {
                    StopAuto(); lastPng = null; captureGeneration++;
                    backupAvailable = Mode == "api" || Mode == "subscription";
                }
                throw;
            } finally {
                busy = autoInFlight = false;
                if (!success || IsDisposed || item.Epoch != route.Epoch) CancelQueued();
                if (gate.Enabled && activity.Remaining(Activity.Now) < 1) gate.End();
                Update();
                if (queued != null) {
                    var next = queued; queued = null;
                    RunQueued(next);
                }
            }
        }
        async void RunQueued(Request item) {
            try { item.Completion.TrySetResult(await Deliver(item)); }
            catch (Exception ex) { item.Completion.TrySetException(ex); }
        }
#if TEST
        internal Func<Map,Task<Map>> MockRequest;
#endif
        async Task<string> SendOnline(Request item) {
            var request = providers.Prepare();
            var lesson = book.Current;
            if (lesson != null) request["lesson"] = lesson.Payload();
            request["automatic"] = item.Automatic;
            if (item.Png != "") request["png"] = item.Png; else request["text"] = item.Text;
            Activity record = activity;
            if (!record.Reserve(item.Automatic, Activity.Now)) throw new UserError("自动用量暂不可用，已暂停。");
            gate.Cancel();
            double started = Now;
            Map result;
            try {
#if TEST
                if (MockRequest != null) result = await MockRequest(request);
                else if (Providers.Paired(Mode)) result = await ai.Send(request);
                else throw new UserError("测试环境禁止外发。");
#else
                result = await ai.Send(request);
#endif
            } catch {
                record.Finish(item.Automatic,Now-started,"failed",false);
                throw;
            }
            string status = result.Flag("quiet") ? "quiet" : result.Flag("duplicate") ? "duplicate" : "posted";
            record.Finish(item.Automatic,Now-started,status,result.Flag("correction"));
            Ensure(item.Epoch);
            if (lesson != null && result.Str("step") != "") {
                try { book.Append(lesson.id,item.Text,result.Str("step")); }
                catch { return "已收到回复，但本题进展未能保存。"; }
            }
            if (status == "quiet") return manualReceipt ? "看过了，继续。" : "";
            if (status == "duplicate") return manualReceipt ? "仍需留意上一条提醒。" : "";
            canVote = true;
            RefreshHistory();
            return result.Flag("correction") ? "请检查标出的推导步骤。" : "收到新回复。";
        }
        async Task<string> CheckAgy() {
            if (loggingIn || busy) throw new UserError("请等待当前操作结束。");
            loggingIn = true; Update();
            try {
                var check = await ai.Send(new { check = "agy" });
                if (!check.Flag("ok")) throw new UserError("未找到已验证的 Antigravity CLI。");
                return "Google 签名已验证。请确保已在 CLI 登录，额度以实际请求为准。";
            } finally { loggingIn = false; Update(); }
        }
        void RequireIdle() {
            if (busy || capturing || loggingIn || queued != null) throw new UserError("请等待当前操作结束。");
        }
        async Task StartAuto(bool confirmed) {
            RequireIdle();
            var current = editor();
            if (!confirmed || (!Cloud && !route.AllowsAuto)) throw new UserError("请先选择支持自动点评的方式并确认。");
            if (current == null || !current.ScratchOpen) throw new UserError("请先打开草稿本。");
            int epoch = route.Epoch;
            if (Cloud && Providers.Paired(Mode)) providers.Prepare();
            if (route.Private) await current.MarkInitial(true);
            Ensure(epoch);
            if (current != editor() || !current.ScratchOpen) throw new UserError("请重新打开草稿本。");
            using (route.Lease(epoch)) gate.Begin(Activity.Now);
            Update(route.Private ? "自动点评仅包含本轮新增笔迹。" : "自动点评已开启，回到草稿本写下新笔迹后生效。");
        }


        protected override async Task<object> HandleRequest(string op, Map data) {
            SyncRoute();
            int ticket = (int)data.Number("epoch",route.Enabled ? -1 : route.Epoch);
            switch (op) {
                case "status": return State();
                case "pin": TopMost = !TopMost; Update(); return "";
                case "scratch": toScratch(); return "";
                case "stop": StopAuto(); Update("自动点评已停止，已发送的请求仍会返回。"); return "";
                case "selectRoute":
                    RequireIdle();
                    route.Choose(data.Str("target"),ticket,data.Flag("confirmed"));
                    ResetRoute(); RefreshHistory(); Update("已切换到「"+route.Title+"」。");
                    return "";
            }
            Ensure(ticket);
            if (!route.General && (op == "settings" || op == "configure" || op == "login" || op == "checkAgy" || op == "copyMcp"))
                throw new UserError("当前对话单独接收请求。请先结束接管并选择通用辅导。");
            switch (op) {
                case "settings":
                    RequireIdle(); StopAuto(); previewed = backupAvailable = false; book.Detach(); Update(); break;
                case "configure":
                    RequireIdle(); StopAuto(); lastPng = null; book.Detach(); previewed = false;
                    if (data.Str("mode") == "agy") await CheckAgy();
                    Ensure(ticket);
                    using (route.Lease(ticket)) providers.Configure(data);
                    backupAvailable = false;
                    Update(data.Flag("remove") ? "本机密钥已删除。" : "已保存接入方式。"); break;
                case "copyMcp":
                    RequireIdle();
                    Clipboard.SetText(providers.MCP(data.Str("mode")));
                    return "已复制 MCP 配置。请在助手对话中调用 ink_pair。";
                case "login": return await Login(data.Flag("launch"));
                case "checkAgy": return await CheckAgy();
                case "study":
                    RequireIdle(); StopAuto(); Update();
                    return book.View(activity,Cloud || route.Private,route.Epoch);
                case "saveStudy":
                    RequireIdle(); StopAuto();
                    using (route.Lease(ticket)) book.Save(data,activity,Cloud || route.Private);
                    Update("辅导设置已保存。"); break;
                case "vote":
                    if (!canVote) throw new UserError("请等待新回复。");
                    using (route.Lease(ticket)) activity.Vote(data.Flag("accepted"));
                    canVote = false; Update("已记录本次反馈。"); break;
                case "ask": return await Ask(data.Str("text"), false);
                case "look": return await Ask("",true);
                case "start": await StartAuto(data.Flag("confirmed")); break;
                default: throw new UserError("不支持的请求。");
            }
            return "";
        }
        protected override void Dispose(bool disposing) {
            if (disposing) { StopAuto(); CancelQueued(); poll.Dispose(); ai.Dispose(); lastPng = null; }
            base.Dispose(disposing);
        }
    }
}
