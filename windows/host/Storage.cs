using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace InkSuite {
    using Map = Dictionary<string, object>;

    internal static class Json {
        static JavaScriptSerializer Serializer() {
            return new JavaScriptSerializer { MaxJsonLength = 300000000, RecursionLimit = 50 };
        }
        public static T Decode<T>(string data) { return Serializer().Deserialize<T>(data); }
        public static string Encode(object data) { return Serializer().Serialize(data); }
        public static Map Parse(string text) { return Serializer().Deserialize<Map>(text); }
        public static string Str(this Map data, string key, string fallback = "") {
            object value;
            return data != null && data.TryGetValue(key, out value) && value is string ? (string)value : fallback;
        }
        public static bool Flag(this Map data, string key, bool fallback = false) {
            object value;
            return data != null && data.TryGetValue(key, out value) && value is bool ? (bool)value : fallback;
        }
        public static double Number(this Map data, string key, double fallback = 0) {
            double value;
            return data.ContainsKey(key) && double.TryParse(Convert.ToString(data[key], CultureInfo.InvariantCulture),
                NumberStyles.Float, CultureInfo.InvariantCulture, out value) && !double.IsInfinity(value) && !double.IsNaN(value)
                    ? value : fallback;
        }
    }

    internal class UserError : Exception {
        public UserError(string message) : base(message) {}
    }

    internal static class Store {
#if TEST
        public static readonly string App = Environment.GetEnvironmentVariable("INK_TEST_APP");
        public static readonly string Root = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "InkSuite");
#else
        public static readonly string App = AppDomain.CurrentDomain.BaseDirectory;
        public static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "InkSuite");
#endif
        public static readonly string Res = Path.Combine(App, "resources");
        public static readonly string Ui = Path.Combine(App, "ui");
        public static readonly string Tutor = Path.Combine(Root, "Tutor");
        public static readonly Encoding Utf8 = new UTF8Encoding(false, true);
        public const int MaxDoc = 128 * 1024 * 1024;

        public static string Read(string path, int max = MaxDoc) {
            var file = new FileInfo(path);
            if (!file.Exists) return "";
            if (file.Length > max) throw new UserError("文件超过大小限制，请拆分后再试。");
            return File.ReadAllText(path, Utf8);
        }

        public static string ReadDraft(string path) {
            string value = Read(path);
            if (String.IsNullOrWhiteSpace(value) && (File.Exists(path) || File.Exists(path + ".bak")))
                throw new UserError("草稿文件不完整。");
            return value;
        }

        static readonly HashSet<string> recovered = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        public static string Recover(string path) {
            // The renderer calls this only after its document validator rejects the draft.
            // Retain the original bytes before autosave can replace either generation.
            string backup = path + ".bak";
            if (File.Exists(path) || File.Exists(backup)) {
                string recovery = Path.Combine(Root, "Recovery");
                Directory.CreateDirectory(recovery);
                string name = Path.GetFileNameWithoutExtension(path) + "-" +
                    DateTime.Now.ToString("yyyyMMdd-HHmmss-fff", CultureInfo.InvariantCulture) + "-" +
                    Guid.NewGuid().ToString("N").Substring(0, 6) + ".json";
                if (File.Exists(path)) File.Copy(path, Path.Combine(recovery, name));
                if (File.Exists(backup)) File.Copy(backup, Path.Combine(recovery, name + ".bak"));
            }
            recovered.Add(path);
            try { return Read(backup); }
            catch (DecoderFallbackException) { return ""; }
            catch (UserError) { return ""; }
        }

        static readonly Dictionary<string, DateTime> checkpoints = new Dictionary<string, DateTime>();
        public static string ArchiveDir(string file) {
            return Path.Combine(Root, "History", Path.GetFileNameWithoutExtension(file));
        }
        // Always archive the previous complete document before a deliberate replacement.
        // The per-save .bak and damaged-file recovery remain independent of the 12 snapshots.
        public static void SaveDraft(string file, string text, bool checkpoint = false) {
            if (String.IsNullOrWhiteSpace(text) || Utf8.GetByteCount(text) > MaxDoc)
                throw new UserError("内容为空或超过 128 MiB。原稿已保留。");
            DateTime last, now = DateTime.UtcNow;
            bool due = checkpoint || !checkpoints.TryGetValue(file, out last) || now - last >= TimeSpan.FromMinutes(5);
            string folder = ArchiveDir(file);
            if (due && File.Exists(file) && !recovered.Contains(file)) {
                Directory.CreateDirectory(folder);
                string suffix = now.ToLocalTime().ToString("yyyy-MM-dd HH-mm-ss-fffffff", CultureInfo.InvariantCulture)
                    + "-" + Guid.NewGuid().ToString("N").Substring(0, 8);
                File.Copy(file, Path.Combine(folder, "Ink-" + suffix + ".json"));
            }
            Write(file, text, true);
            if (due) {
                checkpoints[file] = now;
                if (Directory.Exists(folder)) try {
                    var snapshots = Directory.GetFiles(folder, "Ink-*.json")
                        .Where(s => Regex.IsMatch(Path.GetFileName(s), @"^Ink-\d{4}-\d\d-\d\d \d\d-\d\d-\d\d-\d{7}-[0-9a-f]{8}\.json$"))
                        .OrderByDescending(s => File.GetCreationTimeUtc(s)).ThenByDescending(s => s, StringComparer.Ordinal);
                    foreach (var old in snapshots.Skip(12)) File.Delete(old);
                } catch (IOException) {} catch (UnauthorizedAccessException) {}
            }
        }

        public static void FlushDraft(string path, string text) {
            if (text != "" && (recovered.Contains(path) || text != Read(path))) SaveDraft(path, text);
        }

        // Keep the previous draft until the new version has reached disk. Never
        // truncate a user-selected destination if generating its replacement fails.
        public static void Write(string path, string text, bool backup = false) {
            var bytes = Utf8.GetBytes(text);
            if (backup && bytes.Length > MaxDoc) throw new UserError("草稿超过 128 MiB，请分成多份作业。");
            // Do not rotate corrupt bytes over the good backup on the first write after recovery.
            Write(path, bytes, backup && !recovered.Contains(path));
            recovered.Remove(path);
        }
        public static void Write(string path, byte[] bytes, bool backup = false) {
            string dir = Path.GetDirectoryName(path);
            Directory.CreateDirectory(dir);
            string temp = Path.Combine(dir, "." + Guid.NewGuid().ToString("N") + ".tmp");
            try {
                using (var file = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                    file.Write(bytes, 0, bytes.Length);
                    file.Flush(true);
                }
                Commit(temp, path, backup);
            } finally { if (File.Exists(temp)) File.Delete(temp); }
        }
        public static void Commit(string temp, string path, bool backup = false) {
            if (File.Exists(path)) File.Replace(temp, path, backup ? path + ".bak" : null);
            else File.Move(temp, path);
        }

        public static string SafeName(string title) {
            var s = Regex.Replace(title, @"[\\/:*?""<>|\x00-\x1f]", "-");
            if (s.Length > 90) s = s.Substring(0, char.IsHighSurrogate(s[89]) ? 89 : 90);
            s = s.TrimEnd(' ', '.').TrimStart();
            if (s.Length == 0) return "数学作业";
            if (Regex.IsMatch(s, @"^(con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³])(\.|$)", RegexOptions.IgnoreCase))
                return "_" + s;
            return s;
        }

        static readonly string SettingsPath = Path.Combine(Root, "settings.json");
        public static Map Settings = new Map();
        public static void Init() {
            Directory.CreateDirectory(Root);
            Directory.CreateDirectory(Tutor);
            try {
                Settings = Json.Parse(Read(SettingsPath, 100000)) ?? new Map();
            } catch (Exception) { Settings = new Map(); }
        }
        public static void Update(string key, object value) {
            var changed = new Map(Settings);
            changed[key] = value;
            Write(SettingsPath, Json.Encode(changed));
            Settings = changed;
        }

        public static string Error(Exception ex) {
            if (ex is UserError) return ex.Message;
            if (ex is UnauthorizedAccessException) return "没有写入权限，请换一个可用目录。";
            if (ex is IOException) return "读写失败，请检查磁盘空间、文件占用和目录权限。";
            if (ex is DecoderFallbackException) return "文件不是有效的 UTF-8 文本。";
            return "操作未完成，原稿已保留。请重试。";
        }
    }
}
