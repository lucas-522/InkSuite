using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

static class Launcher {
    [STAThread] static int Main() {
        try {
            var dir = AppDomain.CurrentDomain.BaseDirectory;
#if BOARD
            const string mode = "--board";
#else
            const string mode = "--tutor";
#endif
            Process.Start(new ProcessStartInfo(Path.Combine(dir, "InkTeX.exe"), mode)
                { UseShellExecute = false, WorkingDirectory = dir });
            return 0;
        } catch {
            MessageBox.Show("请将 InkTeX、InkBoard 和 InkTutor 保存在同一个完整的 InkSuite 文件夹中。", "InkSuite");
            return 1;
        }
    }
}
