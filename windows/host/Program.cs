using System;
using System.Diagnostics;
using System.IO;
using System.Security.Principal;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;

namespace InkSuite {
    internal sealed class Suite : ApplicationContext {
        internal Editor Editor;
        internal Tutor Tutor;
        readonly EventWaitHandle[] requests;
        readonly System.Windows.Forms.Timer dispatch;

        public Suite(EventWaitHandle[] signals, int requested) {
            requests = signals;
            Open(requested);
            dispatch = new System.Windows.Forms.Timer { Interval = 150 };
            dispatch.Tick += (s,e) => {
                for (int i = 0; i < requests.Length; i++)
                    if (requests[i].WaitOne(0)) Open(i);
            };
            dispatch.Start();
        }

        internal void Open(int which) {
            if (which == 2) {
                if (Tutor == null) {
                    Tutor = new Tutor(() => Editor, () => Open(3));
                    Tutor.FormClosed += (s,e) => { Tutor = null; CheckExit(); };
                    Tutor.Show();
                } else Tutor.Raise();
                return;
            }
            if (Editor == null) {
                Editor = new Editor(which == 1);
                Editor.ShowTutor = () => Open(2);
                Editor.Stroke += ink => { if (Tutor != null) Tutor.Ink(ink); };
                Editor.ScratchVisibility += open => { if (Tutor != null) Tutor.Visibility(open); };
                Editor.FormClosed += (s,e) => { Editor = null; if (Tutor != null) Tutor.Visibility(false); CheckExit(); };
                Editor.Show();
            } else if (which == 1) Editor.Board();
            else Editor.Raise();
            if (which == 3) ToScratch();
        }
        async void ToScratch() {
            var current = Editor;
            try {
                await current.Loaded.Task;
                if (!current.IsDisposed)
                    await current.Core.ExecuteScriptAsync("if(!scratchPad.open)scratchPad.toggle()");
            } catch {}
        }
        void CheckExit() {
            if (Editor == null && Tutor == null) {
                if (dispatch != null) dispatch.Stop();
                ExitThread();
            }
        }
    }

    internal static class Program {
        [STAThread]
        static int Main(string[] args) {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            try {
                if (args.Length > 0 && args[0] == "--check") {
                    int major;
                    string version = CoreWebView2Environment.GetAvailableBrowserVersionString();
                    return int.TryParse(version.Split('.')[0], out major) && major >= 109 ? 0 : 2;
                }
                var id = @"Local\InkSuite.Win." + WindowsIdentity.GetCurrent().User.Value;
                int action = args.Length == 0 ? 0 : args[0] == "--board" ? 1 : args[0] == "--tutor" ? 2 : 0;
                var signals = new EventWaitHandle[3];
                for (int i = 0; i < signals.Length; i++)
                    signals[i] = new EventWaitHandle(false, EventResetMode.AutoReset, id + ".open" + i);
                bool first;
                using (var mutex = new Mutex(true, id, out first)) {
                    if (!first) { signals[action].Set(); return 0; }
                    using (var active = new Mutex(false, @"Local\InkSuite.Windows.Active")) {
                        Store.Init();
                        using (var context = new Suite(signals, action)) Application.Run(context);
                    }
                    mutex.ReleaseMutex();
                }
                foreach (var signal in signals) signal.Dispose();
                return 0;
            } catch (Exception ex) {
                if (args.Length > 0 && args[0] == "--check") return 2;
                MessageBox.Show(ex is WebView2RuntimeNotFoundException ?
                    "请先安装 Microsoft Edge WebView2 运行时。" :
                    "无法启动 InkSuite。请检查安装文件是否完整，且当前用户可写入本地应用数据目录。\n" + Store.Error(ex),
                    "InkSuite", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }
}
