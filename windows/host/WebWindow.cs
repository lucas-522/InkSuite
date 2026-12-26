using System;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string, object>;

    internal abstract class WebWindow : Form {
        const string Domain = "inksuite.invalid";
        internal const string Origin = "https://" + Domain + "/";
        internal readonly WebView2 Web = new WebView2();
        static Task<CoreWebView2Environment> env;
        internal CoreWebView2 Core { get { return Web.CoreWebView2; } }
        internal readonly string Page;
        internal readonly TaskCompletionSource<bool> Loaded = new TaskCompletionSource<bool>();
        internal bool IsReady { get { return Loaded.Task.Status == TaskStatus.RanToCompletion; } }

        protected WebWindow(string page, string title, string icon) {
            Page = Origin + page;
            Text = title;
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.None;
            BackColor = Color.FromArgb(246, 249, 248);
            Icon = Icon.ExtractAssociatedIcon(Path.Combine(Store.App, icon + ".exe"));
            Web.Dock = DockStyle.Fill;
            Web.AllowExternalDrop = false;
            Web.DefaultBackgroundColor = BackColor;
            Controls.Add(Web);
        }
        internal static async Task<CoreWebView2> Create(WebView2 web, string url) {
            if (env == null) {
                var options = new CoreWebView2EnvironmentOptions { Language = "zh-CN" };
                env = CoreWebView2Environment.CreateAsync(null, Path.Combine(Store.Root, "WebView2"), options);
            }
            await web.EnsureCoreWebView2Async(await env);
            var core = web.CoreWebView2;
            core.SetVirtualHostNameToFolderMapping(Domain, Store.Ui, CoreWebView2HostResourceAccessKind.Deny);
            core.Settings.AreHostObjectsAllowed = false;
            core.Settings.AreBrowserAcceleratorKeysEnabled = false;
            core.Settings.AreDevToolsEnabled = false;
            core.Settings.IsZoomControlEnabled = false;
            core.Settings.IsPinchZoomEnabled = false;
            core.Settings.IsSwipeNavigationEnabled = false;
            core.Settings.IsStatusBarEnabled = false;
            core.Settings.IsGeneralAutofillEnabled = false;
            core.Settings.IsPasswordAutosaveEnabled = false;
            core.Settings.AreDefaultScriptDialogsEnabled = false;
            core.Settings.IsBuiltInErrorPageEnabled = false;
            core.NavigationStarting += (s,e) => { if (e.Uri != url) e.Cancel = true; };
            core.FrameNavigationStarting += (s,e) => e.Cancel = true;
            core.NewWindowRequested += (s,e) => e.Handled = true;
            core.DownloadStarting += (s,e) => e.Cancel = true;
            core.PermissionRequested += (s,e) => e.State = CoreWebView2PermissionState.Deny;
            core.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All);
            core.WebResourceRequested += (s,e) => {
                if (!e.Request.Uri.StartsWith(Origin, StringComparison.Ordinal) &&
                    !e.Request.Uri.StartsWith("data:", StringComparison.Ordinal))
                    e.Response = core.Environment.CreateWebResourceResponse(null, 403, "Forbidden", "");
            };
            return core;
        }
        protected override async void OnShown(EventArgs e) {
            base.OnShown(e);
            try {
                await Create(Web, Page);
                Core.WebMessageReceived += Receive;
                Core.NavigationCompleted += (sender, args) => {
                    if (!args.IsSuccess) Loaded.TrySetException(new UserError("无法加载本地界面，请完整解压或重新安装。"));
                };
                Core.ProcessFailed += (sender,args) => {
                    if (args.ProcessFailedKind == CoreWebView2ProcessFailedKind.RenderProcessExited ||
                        args.ProcessFailedKind == CoreWebView2ProcessFailedKind.BrowserProcessExited) {
                        if (!IsDisposed) BeginInvoke((Action)delegate {
                            if (!IsDisposed) {
                                MessageBox.Show(this, "界面进程意外结束。请重新打开应用，检查上次自动保存的内容。", "InkSuite");
                                Close();
                            }
                        });
                    }
                };
                Core.Navigate(Page);
                if (await Task.WhenAny(Loaded.Task, Task.Delay(30000)) != Loaded.Task)
                    throw new UserError("界面加载超时，请检查安装包是否完整。");
                await Loaded.Task;
                if (!IsDisposed) Web.Focus();
            } catch (Exception ex) {
                Loaded.TrySetException(ex);
#if TEST
                Console.Error.WriteLine(ex);
#else
                if (!IsDisposed) {
                    MessageBox.Show(this, ex is UserError ? ex.Message :
                        "无法启动 WebView2。请安装或修复 Microsoft Edge WebView2 运行时，并确认应用目录完整。",
                        "InkSuite", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                }
#endif
            }
        }
#if TEST
        internal int GuideRequests;
#endif
        void OpenGuide() {
            // Fixed local path, chosen by the host. The renderer never supplies a URL.
            try {
                var path = Path.Combine(Store.Ui, "guide.html");
                if (!File.Exists(path)) throw new FileNotFoundException();
#if TEST
                GuideRequests++;
#else
                var start = new System.Diagnostics.ProcessStartInfo(path) { UseShellExecute = true };
                using (var opened = System.Diagnostics.Process.Start(start)) {}
#endif
            } catch (Exception) {
                throw new UserError(@"无法打开指南，请在安装目录中打开 ui\guide.html。");
            }
        }
        void Receive(object sender, CoreWebView2WebMessageReceivedEventArgs e) {
            if (e.Source != Page || IsDisposed || Core.Source != Page) return;
            var raw = e.WebMessageAsJson;
            // Defer native dialogs outside the WebView2 event callback.
            BeginInvoke((Action)(async () => {
                if (IsDisposed || Core == null || Core.Source != Page) return;
                int id = 0;
                try {
                    var req = Json.Parse(raw);
                    if (req == null || !req.ContainsKey("id") || !(req["id"] is int)) return;
                    id = (int)req["id"];
                    if (id <= 0) return;
                    object result;
                    if (req.Str("op") == "ready") {
                        result = true;
                        Loaded.TrySetResult(true);
                    } else if (req.Str("op") == "guide") {
                        OpenGuide();
                        result = true;
                    } else result = await HandleRequest(req.Str("op"), req);
                    Post(new { id, result });
                } catch (Exception ex) {
#if TEST
                    Console.WriteLine("Host rejected request " + id + " (" + ex.GetType().Name + ")");
#endif
                    Post(new { id, error = Store.Error(ex) });
                }
            }));
        }
        protected abstract Task<object> HandleRequest(string op, Map data);
        internal void Post(object o) {
            if (IsDisposed || Disposing) return;
            try {
                if (Core != null && Core.Source == Page) Core.PostWebMessageAsJson(Json.Encode(o));
            } catch (InvalidOperationException) {
                // WebView2 can shut down before a pending worker completes.
            } catch (System.Runtime.InteropServices.COMException) {
                // ProcessFailed handles renderer failures and the recovery notice.
            }
        }
        public void Raise() {
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Show(); Activate(); BringToFront();
            if (IsReady) Web.Focus();
        }
    }
}
