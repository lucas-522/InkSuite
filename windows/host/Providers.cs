using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text.RegularExpressions;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string,object>;

    internal sealed class Providers {
        string pairing = "";
        public string Mode { get { return Store.Settings.Str("mode", "local"); } }
        public static bool Api(string mode) { return mode == "api" || mode == "deepseek" || mode == "gemini"; }
        public static bool Paired(string mode) { return mode == "mcp" || mode == "antigravity"; }
        public bool NeedsPair { get { return Paired(Mode) && pairing == ""; } }
        // Keep the original OpenAI fields when upgrading the previous Windows preview.
        string KeyName(string mode) { return mode == "api" ? "protectedKey" : mode + "ProtectedKey"; }
        string ModelName(string mode) { return mode == "api" ? "model" : mode + "Model"; }
        string Model(string mode) {
            return Store.Settings.Str(ModelName(mode),
                mode == "gemini" ? "gemini-helium" : mode == "deepseek" ? "deepseek-flash" : "gpt-5.4-mini");
        }
        public object PublicSettings() {
            var services = new Map();
            foreach (string mode in new [] { "api", "deepseek", "gemini" })
                services[mode] = new { model = Model(mode), saved = Store.Settings.Str(KeyName(mode)) != "" };
            return services;
        }
        static void CheckApi(string mode, string key, string model) {
            if (!Regex.IsMatch(model, @"\A[a-zA-Z0-9_.:-]{1,120}\z") ||
                Regex.IsMatch(model, @"^(sk-|aiza|aq\.|bearer|ya29\.)", RegexOptions.IgnoreCase))
                throw new UserError("请检查模型 ID，不要把密钥粘在模型栏。");
            string lower = key.ToLowerInvariant();
            bool google = lower.StartsWith("aiza") || lower.StartsWith("aq.");
            if (!Regex.IsMatch(key, @"\A[!-~]{8,512}\z") || (mode == "gemini" && lower.StartsWith("sk-")) ||
                (mode != "gemini" && google) || (mode == "deepseek" && (lower.StartsWith("sk-proj-") || lower.StartsWith("sk-svcacct-"))))
                throw new UserError("请检查密钥是否属于当前选择的服务。");
        }
        string Reveal(string mode) {
            try {
                return Store.Utf8.GetString(ProtectedData.Unprotect(
                    Convert.FromBase64String(Store.Settings.Str(KeyName(mode))), null, DataProtectionScope.CurrentUser));
            } catch { throw new UserError("无法读取此服务的 API Key，请重新保存。"); }
        }
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern bool WaitNamedPipe(string name, uint timeout);
        static void VerifyPair(string mode, string code) {
            if (!Paired(mode) || !Regex.IsMatch(code, @"\A[0-9a-f]{10}\z"))
                throw new UserError("请填入所选助手提供的 10 位连接码。");
            string pipe = @"\\.\pipe\InkSuite-" + WindowsIdentity.GetCurrent().User.Value + "-" + mode + "-" + code;
            if (!WaitNamedPipe(pipe, 100)) throw new UserError("未找到对应的助手，请在目标对话中调用 ink_pair 后重新配对。");
        }
        public string MCP(string mode) {
            if (!Paired(mode)) throw new UserError("请选择本机 MCP 助手。");
            var server = new { command = Path.Combine(Store.Res, @"python\python.exe"),
                args = new [] { "-I", "-B", "-X", "utf8", "-u", Path.Combine(Store.Res, @"tutor\ink_mcp.py"), mode } };
            return Json.Encode(new { mcpServers = new { inksuite = server } });
        }
        public void Configure(Map data) {
            string mode = data.Str("mode");
            if (!Api(mode) && !Paired(mode) && mode != "subscription" && mode != "agy" && mode != "desktop" && mode != "local")
                throw new UserError("请选择接入方式。");
            var prefs = new Map(Store.Settings);
            string code = data.Str("pairing").Trim().ToLowerInvariant();
            if (Paired(mode)) {
                if (code == "" && Mode == mode) code = pairing;
                VerifyPair(mode, code);
            }
            if (data.Flag("remove")) {
                string target = data.Str("removeMode", Api(mode) ? mode : "api");
                if (!Api(target)) throw new UserError("请选择要移除密钥的服务。");
                prefs.Remove(KeyName(target));
                if (target == mode) mode = "local";
            }
            if (Api(mode)) {
                string model = data.Str("model").Trim(), key = data.Str("key").Trim();
                prefs[ModelName(mode)] = model;
                if (key != "") {
                    CheckApi(mode, key, model);
                    prefs[KeyName(mode)] = Convert.ToBase64String(ProtectedData.Protect(
                        Store.Utf8.GetBytes(key), null, DataProtectionScope.CurrentUser));
                } else {
                    if (prefs.Str(KeyName(mode)) == "") throw new UserError("请填写此服务的 API Key。");
                    CheckApi(mode, Reveal(mode), model);
                }
            }
            prefs["mode"] = mode; prefs["tutorSetup"] = true;
            Store.Write(Path.Combine(Store.Root,"settings.json"), Json.Encode(prefs));
            Store.Settings = prefs;
            pairing = Paired(mode) ? code : "";
        }
        public Map Prepare() {
            string mode = Mode;
            var request = new Map { {"mode",mode} };
            if (Api(mode)) {
                string key = Reveal(mode);
                CheckApi(mode,key,Model(mode));
                request["key"] = key; request["model"] = Model(mode);
            } else if (Paired(mode)) {
                VerifyPair(mode, pairing);
                request["pairing"] = pairing;
            } else if (mode != "subscription" && mode != "agy") throw new UserError("未选择在线辅导方式。");
            return request;
        }
    }
}
