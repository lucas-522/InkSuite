using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string,object>;

    // beta.8 uses a rolling hour, not a count per window or per session.
    // This file is deliberately free of questions, answers, credentials and image data.
    internal sealed class Activity {
        public sealed class Counts {
            public string date;
            public int automatic, manual, quiet, duplicate, corrections, failures, finished, accepted, dismissed;
            public double seconds;
        }
        public sealed class Record {
            public string mode = "balanced";
            public List<double> times = new List<double>();
            public double manual;
            public List<string> results = new List<string>();
            public List<string> receipts = new List<string>();
            public Counts daily = new Counts();
        }
        readonly string file;
        Record record = new Record();
        public bool Blocked { get; private set; }
        public string Mode { get { return record.mode; } }
        public static bool Valid(string mode) { return mode == "balanced" || mode == "practice" || mode == "economy"; }
        public static double Now { get { return DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()/1000.0; } }
        internal Activity(string folder) {
            if (folder == null) { Blocked = true; return; }
            file = Path.Combine(folder, "activity.json");
            if (!File.Exists(file)) return;
            try {
                var saved = Store.Read(file, 500000);
                var r = Json.Decode<Record>(saved);
                var raw = Json.Parse(saved);
                if (!raw.ContainsKey("times") || !raw.ContainsKey("mode") || !Valid(r.mode) || r.times == null ||
                    r.results == null || r.receipts == null || r.daily == null || r.times.Count > 30 ||
                    r.times.Any(t => t <= 0 || Double.IsNaN(t) || Double.IsInfinity(t))) throw new FormatException();
                r.times.Sort();
                record = r;
            } catch { Blocked = true; }
        }
        Counts Today() {
            string date = DateTime.Now.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            if (record.daily.date != date) record.daily = new Counts { date = date };
            return record.daily;
        }
        bool Save() {
            if (Blocked) return false;
            try { Store.Write(file, Json.Encode(record)); return true; }
            catch { Blocked = true; return false; }
        }
        public int Limit { get { return Mode == "economy" ? 8 : Mode == "practice" ? 30 : 15; } }
        public int Remaining(double now) {
            if (Blocked || Double.IsInfinity(now) || Double.IsNaN(now)) return 0;
            return Math.Max(0, Limit - record.times.Count(t => now-t < 3600));
        }
        public double Delay(string signal) {
            if (Mode == "practice") return 5;
            if (Mode == "economy") return 10;
            return signal == "small" ? 12 : 8;
        }
        public double Interval {
            get {
                if (Mode == "economy") return 480;
                if (Mode == "practice") return 60;
                if (record.results.LastOrDefault() == "correction") return 45;
                int quiet = record.results.AsEnumerable().Reverse().TakeWhile(s => s == "quiet").Count();
                return quiet >= 3 ? 600 : quiet == 2 ? 360 : 180;
            }
        }
        public double Wait(double now) {
            if (Blocked || Double.IsNaN(now) || Double.IsInfinity(now)) return Double.PositiveInfinity;
            double next = 0;
            if (record.times.Count > 0) next = record.times.Last() + Interval;
            if (record.manual > 0) next = Math.Max(next, record.manual + (Mode == "balanced" ? 60 : 45));
            if (record.times.Count >= Limit) next = Math.Max(next, record.times[record.times.Count-Limit] + 3600);
            return Math.Max(0, next-now);
        }
        public void Select(string mode, bool changedLesson) {
            if (!Valid(mode)) throw new UserError("请选择自动点评模式。");
            if (mode == Mode && !changedLesson) return;
            record.mode = mode;
            record.results.Clear();
            Save();
        }
        // Save before delivery. A remote failure can still consume quota.
        public bool Reserve(bool automatic, double now) {
            var day = Today();
            if (automatic) {
                if (Remaining(now) < 1 || Wait(now) > 0) return false;
                if (record.times.Count == 0 || now - record.times.Last() >= 3600) record.results.Clear();
                record.times.RemoveAll(t => now-t >= 3600);
                record.times.Add(now);
                day.automatic++;
            } else {
                record.manual = Math.Max(record.manual, now);
                day.manual++;
            }
            return Save() || !automatic;
        }
        public bool Processed(string id) { return record.receipts.Contains(id); }
        public void Finish(bool automatic, double elapsed, string result, bool correction, string id = null) {
            if (id != null) {
                if (Processed(id)) return;
                record.receipts.Add(id);
                if (record.receipts.Count > 80) record.receipts.RemoveAt(0);
            }
            var day = Today();
            day.finished++; day.seconds += Math.Max(0, elapsed);
            if (result == "failed") day.failures++;
            if (result == "quiet") day.quiet++;
            if (result == "duplicate") day.duplicate++;
            if (correction) day.corrections++;
            if (automatic) {
                record.results.Add(correction ? "correction" : result == "quiet" ? "quiet" : "other");
                if (record.results.Count > 3) record.results.RemoveAt(0);
            }
            Save();
        }
        public void Vote(bool accepted) {
            if (accepted) Today().accepted++; else Today().dismissed++;
            if (!Save()) throw new UserError("用量记录无法写入，已暂停自动点评。");
        }
        public object Summary() {
            return new { mode = Mode, limit = Limit, remaining = Remaining(Now), blocked = Blocked, daily = Today() };
        }
    }

    internal sealed class ReviewGate {
        readonly Activity activity;
        double due = Double.PositiveInfinity;
        public int Revision { get; private set; }
        public bool Enabled { get; private set; }
        public ReviewGate(Activity value) { activity = value; }
        public void Begin(double now) {
            Cancel();
            if (activity.Blocked) throw new UserError("用量记录无法读写，自动点评已暂停。");
            if (activity.Remaining(now) == 0) throw new UserError("已用完最近一小时的自动点评次数，请稍后再试。");
            Enabled = true;
        }
        public void End() { Enabled = false; Cancel(); }
        public void Cancel() { Revision++; due = Double.PositiveInfinity; }
        public void Ink(bool active, double now, string signal = "normal") {
            Cancel();
            if (Enabled && active) due = now + activity.Delay(signal);
        }
        public bool Ready(double now) {
            return Enabled && now >= due && activity.Remaining(now) > 0 && activity.Wait(now) <= 0;
        }
    }


    internal sealed class Notebook {
        public sealed class Lesson {
            public string id = "", title = "", problem = "", goal = "", constraints = "", style = "";
            public List<string> steps = new List<string>();
            internal Map Payload() {
                return new Map { {"title",title}, {"题目",problem}, {"证明或计算目标",goal},
                    {"方法限制",constraints}, {"教学偏好",style}, {"近期推导摘要（可能有误）",steps.ToArray()} };
            }
        }
        public static readonly string[] Styles = { "只给一个提示", "先提问，等我尝试", "检查每一步的严谨性", "先讲直观，再给证明", "需要时给完整解答" };
        readonly string path;
        List<Lesson> list = new List<Lesson>();
        int revision;
        public bool Unavailable { get; private set; }
        // An active selection is never persisted or carried over to another provider.
        public string Attached { get; private set; }
        public Lesson Current { get { return list.FirstOrDefault(x => x.id == Attached); } }
        public void Detach() { Attached = null; }
        public Notebook(string folder) {
            if (folder == null) { Unavailable = true; return; }
            path = Path.Combine(folder, "lessons.json");
            if (!File.Exists(path)) return;
            try {
                var saved = Json.Decode<List<Lesson>>(Store.Read(path, 4000000));
                Validate(saved);
                list = saved;
            } catch { Unavailable = true; }
        }
        static void Validate(List<Lesson> values) {
            if (values == null || values.Count > 100) throw new UserError("题库最多保存 100 题。");
            var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var v in values) {
                Guid guid;
                if (v == null || !Guid.TryParseExact(v.id, "D", out guid) || !ids.Add(v.id) || v.steps == null ||
                    v.steps.Count > 5 || v.steps.Any(s => s == null || s.Length > 960) || !Styles.Contains(v.style))
                    throw new UserError("题目格式异常，请重新打开辅导设置。");
                if (String.IsNullOrWhiteSpace(v.title) || v.title.Length > 60 ||
                    (v.problem ?? "").Length > 3000 || (v.goal ?? "").Length > 300 || (v.constraints ?? "").Length > 300)
                    throw new UserError("每题需填写简称，最多 60 字。题干最多 3000 字，目标和方法限制各 300 字。");
            }
        }
        public object View(Activity activity, bool canAttach, int epoch) {
            return new { lessons = list, styles = Styles, attached = Attached, revision, epoch, canAttach,
                         unavailable = Unavailable, activity = activity.Summary() };
        }
        public void Save(Map data, Activity activity, bool canAttach) {
            var mode = data.Str("policy");
            if (!Activity.Valid(mode)) throw new UserError("请选择自动点评方式。");
            if (Unavailable) { activity.Select(mode, false); return; }
            if (data.Number("revision",-1) != revision) throw new UserError("题库已有新进展，请重新打开后编辑。");
            List<Lesson> values;
            try { values = Json.Decode<List<Lesson>>(data.Str("lessons")); }
            catch { throw new UserError("无法读取题目，请检查后重试。"); }
            Validate(values);
            string active = data.Str("attached");
            if (active != "" && (!canAttach || !values.Any(v => v.id == active)))
                throw new UserError("请选中要附带的题目，或取消附题。");
            Store.Write(path, Json.Encode(values));
            list = values; revision++;
            string next = active == "" ? null : active;
            activity.Select(mode, next != Attached);
            Attached = next;
        }
        static string Clip(string s, int n) {
            if (s.Length <= n) return s;
            return s.Substring(0, Char.IsHighSurrogate(s[n-1]) ? n-1 : n);
        }
        public void Append(string id, string question, string note) {
            if (id == null || String.IsNullOrWhiteSpace(note)) return;
            var item = list.FirstOrDefault(v => String.Equals(v.id, id, StringComparison.OrdinalIgnoreCase));
            if (item == null) return;
            string step = (String.IsNullOrEmpty(question) ? "" : "问 " + Clip(question,140) + " · ") + Clip(note.Trim(),320);
            if (item.steps.LastOrDefault() == step) return;
            var previous = item.steps;
            item.steps = previous.Concat(new [] { step }).Skip(Math.Max(0,previous.Count - 4)).ToList();
            try { Store.Write(path, Json.Encode(list)); revision++; }
            catch { item.steps = previous; throw; }
        }
    }
}
