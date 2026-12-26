using System;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

namespace InkSuite {
    // Keep the attachment in memory. Neither viewing a preview nor closing it
    // writes the clipboard, a temporary file, or a question to an external app.
    internal static class Handoff {
        internal static Bitmap Picture(string png) {
            using (var stream = new MemoryStream(Convert.FromBase64String(png)))
            using (var image = Image.FromStream(stream,true,true)) return new Bitmap(image);
        }
        public static bool Confirm(Form owner, string png) {
            return Preview(owner,"",png,false);
        }
        public static void ShowDesktop(Form owner, string text, string png) {
            if (!Preview(owner,text,png,true)) throw new UserError("已取消交接，未发送。");
        }
        static bool Preview(Form owner, string text, string png, bool desktop) {
            using (var picture = png == "" ? null : Picture(png))
            using (var dialog = new Form()) {
                dialog.Text = desktop ? "交给 Gemini 桌面应用" : "确认本次看图范围";
                dialog.Font = SystemFonts.MessageBoxFont;
                dialog.StartPosition = FormStartPosition.CenterParent;
                dialog.TopMost = true;
                dialog.MinimizeBox = dialog.MaximizeBox = false;
                dialog.AutoScaleMode = AutoScaleMode.Dpi;
                dialog.ClientSize = new Size(505,395);
                dialog.MinimumSize = new Size(420,310);
                dialog.Padding = new Padding(14);
                var hint = new Label { Dock = DockStyle.Top, Height = 60,
                    Text = desktop ? "请核对内容，复制后到 Gemini 粘贴、确认发送并查看回复。剪贴板历史可能保留副本。也可以另存文件手动添加。" :
                    "将发送下方的草稿笔迹图，包含被悬浮窗遮挡的区域。请检查是否有无关内容。本次选择的服务只在首次手动看图时提示。" };
                Control body;
                if (picture == null) body = new TextBox { Text = text, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical };
                else body = new PictureBox { Image = picture, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.White };
                body.Dock = DockStyle.Fill;
                var row = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 41, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(0,5,0,0) };
                var cancel = new Button { Text = "取消", AutoSize = true, DialogResult = DialogResult.Cancel };
                var send = new Button { Text = desktop ? (picture == null ? "复制问题" : "复制图片") : "确认查看", AutoSize = true };
                row.Controls.Add(send);
                if (desktop) {
                    var save = new Button { Text = "另存附件…", AutoSize = true };
                    row.Controls.Add(save);
                    save.Click += (s,e) => {
                        try {
                            using (var file = new SaveFileDialog { FileName = picture == null ? "问题.txt" : "笔迹.png",
                                RestoreDirectory = true, Filter = picture == null ? "文本 (*.txt)|*.txt" : "图片 (*.png)|*.png" }) {
                                if (file.ShowDialog(dialog) != DialogResult.OK) return;
                                if (!String.Equals(Path.GetExtension(file.FileName),picture == null ? ".txt" : ".png", StringComparison.OrdinalIgnoreCase))
                                    throw new UserError("请保留默认扩展名。");
                                if (picture == null) Store.Write(file.FileName,text);
                                else Store.Write(file.FileName,Convert.FromBase64String(png));
                                dialog.DialogResult = DialogResult.OK;
                            }
                        } catch (Exception ex) { hint.Text = Store.Error(ex); }
                    };
                }
                send.Click += (s,e) => {
                    try {
                        if (desktop) {
                            if (picture == null) Clipboard.SetText(text);
                            else Clipboard.SetImage(picture);
                        }
                        dialog.DialogResult = DialogResult.OK;
                    } catch { hint.Text = "剪贴板暂不可用，请重试或另存文件。"; }
                };
                row.Controls.Add(cancel);
                dialog.Controls.Add(body); dialog.Controls.Add(row); dialog.Controls.Add(hint);
                dialog.CancelButton = cancel; dialog.ActiveControl = cancel;
                return dialog.ShowDialog(owner) == DialogResult.OK;
            }
        }
    }
}
