using System;
using System.IO;
using System.Linq;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text.RegularExpressions;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string, object>;

    // Optional local conversations. Only a user-owned registration can select folders.
    // Never use a path from a WebView message, a worksheet or a model reply.
    internal sealed class LocalBridge {
        internal sealed class Profile { public string key { get; set; } public string title { get; set; } public string folder { get; set; } }
        internal sealed class Registration {
            public int schema { get; set; }
            public string installation { get; set; }
            public string sessionRoot { get; set; }
            public string switchRoot { get; set; }
            public Profile[] profiles { get; set; }
        }
        public const string Standard = "standard";
        internal static readonly string ConfigFile = Path.Combine(Store.Root, "LocalBridge.json");
        internal static readonly string Root = Path.Combine(Store.Root, "Conversations");
        static readonly SecurityIdentifier User = WindowsIdentity.GetCurrent().User;
        readonly Registration config;
        readonly string registered;
        string binding;
        public bool Enabled { get; private set; }
        public bool Bound { get { return binding != null && binding.StartsWith("bound:"); } }
        public bool Blocked { get { return binding == "blocked"; } }
        public bool AllowsAuto { get; private set; }
        public string Target { get; private set; }
        public int Epoch { get; private set; }
        public string Generation { get; private set; }
        public bool General { get { return Target == Standard; } }
        public bool Private { get { return Target != null && !General; } }
        public string Folder { get { return General ? Store.Tutor : Private ? ProfileFor(Target).folder : null; } }
        public string Title { get { return Private ? ProfileFor(Target).title : General ? "通用辅导" : "选择对话"; } }
        Profile ProfileFor(string target) {
            return config == null ? null : config.profiles.FirstOrDefault(p => p.key == target);
        }
        public object View() {
            var options = config == null ? new Profile[0] : config.profiles;
            return new { enabled = Enabled, bound = Bound, blocked = Blocked, allowsAuto = AllowsAuto,
                target = Target, epoch = Epoch, title = Title, profiles = options.Select(p => new { p.key, p.title }).ToArray() };
        }
        static bool Same(string a, string b) { return String.Equals(a,b,StringComparison.OrdinalIgnoreCase); }
        static bool Valid(string path, bool folder, bool optional = false, bool privateFile = false) {
            try {
                FileAttributes attr;
                try { attr = File.GetAttributes(path); }
                catch (FileNotFoundException) { return optional; }
                catch (DirectoryNotFoundException) { return optional; }
                if ((attr & FileAttributes.ReparsePoint) != 0 || ((attr & FileAttributes.Directory) != 0) != folder) return false;
                FileSystemSecurity acl = folder ? (FileSystemSecurity)Directory.GetAccessControl(path) : File.GetAccessControl(path);
                if (!User.Equals(acl.GetOwner(typeof(SecurityIdentifier)))) return false;
                if (privateFile) foreach (FileSystemAccessRule rule in acl.GetAccessRules(true,true,typeof(SecurityIdentifier))) {
                    var sid = (SecurityIdentifier)rule.IdentityReference;
                    if (rule.AccessControlType == AccessControlType.Allow && !User.Equals(sid) &&
                        !sid.IsWellKnown(WellKnownSidType.LocalSystemSid) && !sid.IsWellKnown(WellKnownSidType.BuiltinAdministratorsSid))
                        return false;
                }
                return true;
            } catch { return false; }
        }
        static bool Validate(Registration value) {
            if (value == null || value.schema != 1 ||
                !Same(value.installation, Store.App.TrimEnd('\\')) || !Same(value.sessionRoot, Root) ||
                !Same(value.switchRoot, Root) || !Valid(Root, true, false, true) ||
                value.profiles == null || value.profiles.Length < 1 || value.profiles.Length > 24) return false;
            if (value.profiles.Any(p => p == null || !Regex.IsMatch(p.key ?? "", @"\A[a-z][a-z0-9_-]{0,47}\z") ||
                p.key == Standard || String.IsNullOrWhiteSpace(p.title) || p.title.Length > 24 || p.title.Any(Char.IsControl) ||
                !Same(p.folder, Path.Combine(Root,"chat-"+p.key)) || !Valid(p.folder, true, false, true))) return false;
            return value.profiles.Select(p => p.key).Distinct().Count() == value.profiles.Length;
        }
        public LocalBridge() {
            try {
                if (Valid(ConfigFile, false, false, true)) {
                    registered = Store.Read(ConfigFile, 65536);
                    var value = Json.Decode<Registration>(registered);
                    if (Validate(value)) config = value;
                }
            } catch {}
            Sync();
        }
        static bool Absent(string path) {
            try { File.GetAttributes(path); return false; }
            catch (FileNotFoundException) { return true; }
            catch (DirectoryNotFoundException) { return true; }
            catch { return false; }
        }
        string Observe() {
            try {
                if (config == null) return registered == null && Absent(ConfigFile) ? "plain" : "blocked";
                if (!Valid(ConfigFile,false,false,true) || Store.Read(ConfigFile,65536) != registered || !Validate(config))
                    return "blocked";
                string owner = null;
                foreach (var p in config.profiles) {
                    foreach (var name in new [] { "notes.json","pulse","activity.json","lessons.json","candidate.json" })
                        if (!Valid(Path.Combine(p.folder,name),false,true)) return "blocked";
                    foreach (var name in new [] { "questions","reviews","events" })
                        if (!Valid(Path.Combine(p.folder,name),true,true)) return "blocked";
                    if (File.Exists(Path.Combine(p.folder,"pulse"))) {
                        if (owner != null) return "blocked";
                        owner = p.key;
                    }
                }
                string path = Path.Combine(Root, "session.json");
                if (Absent(path)) return owner == null ? "idle" : "blocked";
                if (!Valid(path,false) || owner == null) return "blocked";
                var state = Json.Parse(Store.Read(path, 16384));
                if (state.Number("schema") != 1 || state.Str("owner") != owner || !(state["automatic"] is bool) ||
                    !Regex.IsMatch(state.Str("generation"), @"\A[0-9a-f]{32}\z")) return "blocked";
                return "bound:" + owner + ":" + state.Str("generation") + (state.Flag("automatic") ? ":auto" : ":manual");
            } catch { return "blocked"; }
        }
        public bool Sync() {
            string live = Observe();
            if (binding == live) return false;
            binding = live; Epoch++;
            Enabled = binding != "plain";
            Generation = null; AllowsAuto = false;
            Target = Enabled ? null : Standard;
            if (Bound) {
                var parts = binding.Split(':');
                Target = parts[1]; Generation = parts[2]; AllowsAuto = parts[3] == "auto";
            }
            return true;
        }
        public void Choose(string key, int epoch, bool confirm) {
            if (binding != "idle" || Observe() != binding || epoch != Epoch ||
                (key == Standard ? !confirm : ProfileFor(key) == null))
                throw new UserError("对话状态已改变。请先在原对话结束辅导，再重新选择。");
            if (Target != key) { Target = key; Epoch++; }
        }
        // An adapter must hold the same file exclusively when changing ownership.
        public IDisposable Lease(int epoch, bool network = false) {
            FileStream lease = null;
            try {
                if (Enabled && config != null) {
                    var name = Path.Combine(Root,"switch.lock");
                    if (!Valid(Root, true, false, true) || !Valid(name,false,true)) throw new IOException();
                    lease = new FileStream(name,FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.Read);
                }
                if (epoch != Epoch || Target == null || Blocked || (network && !General) || Observe() != binding)
                    throw new IOException();
                return lease;
            } catch {
                if (lease != null) lease.Dispose();
                throw new UserError("对话已切换或暂不可用，未发送。请核对当前对话。");
            }
        }
        public static string Context(Notebook.Lesson item) {
            return item == null ? null : Json.Encode(new { id = item.id, lesson = item.Payload() });
        }
        public void Enqueue(string question, string png, string source, Notebook.Lesson item) {
            bool look = png != "";
            string id = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() + "-" + Guid.NewGuid().ToString("N").Substring(0,8).ToUpperInvariant();
            string path = Path.Combine(Folder, look ? "reviews" : "questions", (look ? "look-" : Private ? "" : "q-") + id);
            string context = Private ? Context(item) : null;
            if (context != null) Store.Write(path + ".context", context);
            try {
                if (look) {
                    if (!String.IsNullOrEmpty(source)) Store.Write(path+".stamp",source);
                    Store.Write(path+".png",Convert.FromBase64String(png));
                }
                else Store.Write(path+".txt",question);
            } catch {
                if (context != null) File.Delete(path+".context");
                if (look && !String.IsNullOrEmpty(source)) File.Delete(path+".stamp");
                throw;
            }
        }


        public static void Withdraw(string folder, string generation) {
            if (generation == null || folder == null) return;
            string file = Path.Combine(folder,"candidate.json");
            try {
                if (Valid(folder,true,false,true) && Valid(file,false) && Json.Parse(Store.Read(file,12000000)).Str("generation") == generation)
                    File.Delete(file);
            } catch {}
        }
        public bool HasCandidate() {
            if (!Private || !Bound) return false;
            string file = Path.Combine(Folder,"candidate.json");
            if (!File.Exists(file)) return false;
            var value = Json.Parse(Store.Read(file,12000000));
            if (value.Str("generation") != Generation || Activity.Now - value.Number("time") > 120) {
                File.Delete(file);
                return false;
            }
            return true;
        }
        public void Candidate(string session, string revision, string png, Notebook.Lesson lesson) {
            if (!Private || !Bound || !AllowsAuto) throw new UserError("当前对话仅支持手动查看。");
            var context = Context(lesson);
            var value = new { generation = Generation, session, source = revision, id = Guid.NewGuid().ToString("D"),
                time = Activity.Now, png, context = context == null ? null : Convert.ToBase64String(Store.Utf8.GetBytes(context)) };
            Store.Write(Path.Combine(Folder,"candidate.json"), Json.Encode(value));
        }
        public bool Consume(Notebook book, Activity activity) {
            if (!Private || activity.Blocked) return false;
            string events = Path.Combine(Folder,"events");
            if (!Directory.Exists(events)) return false;
            bool posted = false;
            using (Lease(Epoch)) {
                foreach (string path in Directory.GetFiles(events,"*.json").OrderBy(x => x).Take(16)) {
                    if (!Valid(path,false)) throw new IOException();
                    var ev = Json.Parse(Store.Read(path,65536));
                    var id = ev.Str("id");
                    var result = ev.Str("status");
                    if (!Regex.IsMatch(id,@"\A[A-Za-z0-9_-]{1,90}\z") ||
                        !new [] {"posted","duplicate","quiet","failed"}.Contains(result)) throw new IOException();
                    if (!activity.Processed(id)) {
                        if (ev.Str("lesson") != "" && !book.Unavailable)
                            book.Append(ev.Str("lesson"),ev.Str("question"),ev.Str("summary"));
                        activity.Finish(ev.Flag("automatic"),ev.Number("seconds"),result,ev.Flag("correction"),id);
                        if (activity.Blocked) throw new IOException();
                        if (result == "posted") posted = true;
                    }
                    File.Delete(path);
                }
            }
            return posted;
        }
    }
}
