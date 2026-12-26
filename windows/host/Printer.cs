using System;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.WinForms;

namespace InkSuite {
    internal static class Printer {
        public static async Task Render(Form parent, string payload, string destination) {
            string page = WebWindow.Origin + "print.html";
            string path = Path.Combine(Path.GetDirectoryName(destination), "." + Guid.NewGuid().ToString("N") + ".pdf");
            using (var view = new WebView2 { Size = new Size(900, 1150), Location = new Point(-1500, 0), TabStop = false }) {
                parent.Controls.Add(view);
                view.SendToBack();
                try {
                    var core = await WebWindow.Create(view, page);
                    var ready = new TaskCompletionSource<int>();
                    core.WebMessageReceived += (s, e) => {
                        if (e.Source != page) return;
                        var response = Json.Parse(e.WebMessageAsJson);
                        if (response.Str("error") != "") ready.TrySetException(new UserError(response.Str("error")));
                        else ready.TrySetResult((int)response.Number("count"));
                    };
                    core.NavigationCompleted += (s,e) => {
                        if (!e.IsSuccess) ready.TrySetException(new UserError("无法加载离线排版资源。"));
                        else core.PostWebMessageAsJson(payload);
                    };
                    core.Navigate(page);
                    if (await Task.WhenAny(ready.Task, Task.Delay(90000)) != ready.Task)
                        throw new UserError("排版超时，请分份导出。");
                    int total = await ready.Task;
                    if (total < 1 || total > 300) throw new UserError("请分段导出，每份最多 300 页。");
                    var settings = core.Environment.CreatePrintSettings();
                    settings.PageWidth = 210.0 / 25.4;
                    settings.PageHeight = 297.0 / 25.4;
                    settings.MarginTop = settings.MarginBottom = settings.MarginLeft = settings.MarginRight = 0;
                    settings.ShouldPrintBackgrounds = true;
                    settings.ShouldPrintHeaderAndFooter = false;
                    var printing = core.PrintToPdfAsync(path, settings);
                    if (await Task.WhenAny(printing, Task.Delay(120000)) != printing)
                        throw new UserError("创建 PDF 超时，请分份导出。");
                    if (!await printing || !File.Exists(path) || new FileInfo(path).Length < 500)
                        throw new UserError("创建 PDF 失败，请确认目录可写和磁盘空间。");
                    Store.Commit(path, destination);
                } finally {
                    parent.Controls.Remove(view);
                    view.Dispose();
                    try { if (File.Exists(path)) File.Delete(path); }
                    catch (IOException) { /* A failed print can still hold its temporary file. */ }
                }
            }
        }
    }
}
