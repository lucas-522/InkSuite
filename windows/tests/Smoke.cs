using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string, object>;

    // Compiled only in a throw-away test directory. No command-line scripting in the app.
    internal sealed partial class Smoke : Form {
        static string root, output;
        Editor editor;
        Tutor tutor;
        int count;

        [STAThread] static int Main(string[] args) {
            root = args[0]; output = AppDomain.CurrentDomain.BaseDirectory;
            Console.OutputEncoding = new UTF8Encoding(false);
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Store.Init();
            Application.Run(new Smoke { Opacity = 0, ShowInTaskbar = false });
            return Environment.ExitCode;
        }
        static string PathIn(string name) { return Path.Combine(output, name); }
        void Check(bool passed, string label) {
            if (!passed) throw new Exception("FAIL " + label);
            Console.WriteLine("PASS " + (++count) + " " + label);
        }
        async Task<object> Eval(WebWindow w, string script) {
            string raw = await w.Core.CallDevToolsProtocolMethodAsync("Runtime.evaluate",
                Json.Encode(new { expression = "(async()=>{" + script + "\n})()", awaitPromise = true, returnByValue = true }));
            var data = Json.Parse(raw);
            if (data.ContainsKey("exceptionDetails")) throw new Exception(raw);
            var result = (Map)data["result"];
            return result.ContainsKey("value") ? result["value"] : null;
        }
        async Task<string> JS(string code) { return Convert.ToString(await Eval(editor, code)); }
        async Task Screenshot(WebWindow w, string name) {
            await Task.Delay(150);
            using (var file = File.Create(PathIn(name + ".png")))
                await w.Core.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png, file);
        }
        async Task Ink(string type, int x, int y, string pointer, double pressure) {
            await editor.Core.CallDevToolsProtocolMethodAsync("Input.dispatchMouseEvent", Json.Encode(new {
                type, x, y, button = "left", buttons = type == "mouseReleased" ? 0 : 1, clickCount = 1,
                pointerType = pointer, force = pressure
            }));
        }
        async Task Key(string code, int key, int modifiers = 0) {
            foreach (var type in new[] { "rawKeyDown", "keyUp" })
                await editor.Core.CallDevToolsProtocolMethodAsync("Input.dispatchKeyEvent", Json.Encode(new {
                    type, code, key = code.StartsWith("Key") ? code.Substring(3).ToLowerInvariant() : code,
                    windowsVirtualKeyCode = key, nativeVirtualKeyCode = key, modifiers
                }));
            await Task.Delay(80);
        }
        async Task TestLayout() {
            double dpi = double.Parse(await JS("return String(devicePixelRatio)"), System.Globalization.CultureInfo.InvariantCulture);
            editor.MinimumSize = new Size(0, 0);
            foreach (int width in new[] { 1440, 1280, 1100, 1050, 991, 960, 880, 866, 864, 800 }) {
                editor.ClientSize = new Size((int)(width*dpi), (int)((width >= 1100 ? 840 : width<880 ? 500 : 635)*dpi));
                await Task.Delay(120);
                string result = await JS(@"
const over=selector=>[...document.querySelectorAll(selector)].filter(e=>e.scrollWidth>e.clientWidth+2)
  .map(e=>[e.id||e.className||e.tagName,e.clientWidth,e.scrollWidth])
boardMode(false);const paper=over('header,main,.line2,#tools,#status')
if($('commit').getBoundingClientRect().bottom>innerHeight+2)paper.push('commit')
boardMode(true);const board=over('.rail,.dock')
await scratchPad.toggle();const scratch=over('.scratchBar,#sDock');await scratchPad.toggle()
return JSON.stringify({w:innerWidth,h:innerHeight,paper,board,scratch})");
                Console.WriteLine("Layout " + result);
                File.AppendAllText(PathIn("layouts.txt"),result + "\n");
                Check(result.Contains("\"paper\":[],\"board\":[],\"scratch\":[]"), "responsive " + width);
                if (width == 800 || width == 880 || width == 1280) {
                    await JS("boardMode(false)");
                    await Screenshot(editor, "paper-" + width);
                    await JS("boardMode(true)");
                }
            }
            editor.ClientSize = new Size(1360, 850);
        }
        void GateTests() {
            var a = new Activity(PathIn("计数"));
            var g = new ReviewGate(a);
            g.Ink(true,1);
            Check(!g.Ready(99), "automatic help off by default");
            g.Begin(1); g.Ink(true,1);
            Check(!g.Ready(8.999) && g.Ready(9), "8s balanced delay");
            g.Ink(true,2,"small");
            Check(!g.Ready(13.99) && g.Ready(14), "short strokes wait another 4s");
            g.Cancel(); Check(!g.Ready(80), "blur/scroll invalidates previous stroke");
            Check(a.Reserve(true,20) && !a.Reserve(true,199.9), "180s balanced cooldown");
            a.Finish(true,1,"posted",true);
            Check(a.Wait(64)==1 && a.Wait(65)==0, "correction reduces cooldown to 45s");
            for (int i=0;i<3;i++) a.Finish(true,1,"quiet",false);
            Check(a.Interval==600 && new Activity(PathIn("计数")).Wait(619)==1, "persistent quiet backoff");
            a.Select("economy",false);
            Check(a.Limit==8 && a.Delay("small")==10 && a.Wait(21)==479,"economy mode");
            a.Select("practice",false);
            Check(a.Limit==30 && a.Delay("small")==5 && a.Wait(21)==59,"practice mode");
            bool reserved=true;
            for (int i=1;i<30;i++) reserved &= a.Reserve(true,20+i*60);
            Check(reserved && !a.Reserve(true,1820) && a.Remaining(3619.99)==0 && a.Remaining(3620)==1,"rolling hour boundary");
            a.Select("balanced",false); g.End();
            a = new Activity(PathIn("计数"));
            Check(a.Remaining(1820)==0 && a.Limit==15 && a.Wait(1820)==2700,"restart and policy change keep usage");
            a.Reserve(false,8000);
            Check(a.Wait(8059)==1 && a.Wait(8060)==0,"manual request pauses automatic feedback");
            a.Finish(false,.75,"posted",true,"receipt-1");
            a.Finish(false,.75,"posted",true,"receipt-1");
            Check(new Activity(PathIn("计数")).Processed("receipt-1"),"receipts persist across restart");
            Store.Write(PathIn(@"故障\activity.json"),"{truncated");
            a = new Activity(PathIn("故障"));
            Check(a.Blocked && !a.Reserve(true,10) && a.Reserve(false,10),"corrupt usage blocks only automatic feedback");
            string file = PathIn("快照.json");
            for(int i=0;i<=14;i++) Store.SaveDraft(file,Json.Encode(new { number=i }),true);
            var history=Directory.GetFiles(Store.ArchiveDir(file),"Ink-*.json");
            Check(history.Length==12 && Store.Read(file+".bak")==Json.Encode(new {number=13}), "snapshot retention and immediate backup");
            string saved=Store.Read(file);
            bool bad=false;
            try {Store.SaveDraft(file,"",true);} catch(UserError){bad=true;}
            Check(bad && Store.Read(file)==saved,"invalid checkpoint never replaces original");
            Check(Store.SafeName("CON.txt") == "_CON.txt" && Store.SafeName(@"极限? <x>  ").EndsWith("-x-"),
                "reserved filenames");
        }
        void CheckLaunchers() {
            string id = @"Local\InkSuite.Win." + System.Security.Principal.WindowsIdentity.GetCurrent().User.Value;
            bool first;
            // Hold the real single-instance mutex so none of the three entry points
            // can open the user's editor or modify the user's application data.
            using (var mutex = new System.Threading.Mutex(true, id, out first)) {
                if (!first) throw new Exception("Please close all InkSuite windows before Smoke.");
                try {
                    string[] apps = { "InkTeX.exe", "InkBoard.exe", "InkTutor.exe" };
                    for (int i = 0; i < apps.Length; i++) {
                        using (var signal = new System.Threading.EventWaitHandle(false, System.Threading.EventResetMode.AutoReset, id + ".open" + i))
                        using (var child = Process.Start(new ProcessStartInfo(Path.Combine(Store.App, apps[i])) {
                            WorkingDirectory = Store.App, UseShellExecute = false, CreateNoWindow = true
                        })) {
                            Check(child.WaitForExit(10000) && child.ExitCode == 0 && signal.WaitOne(6000), apps[i] + " activation signal");
                        }
                    }
                } finally { mutex.ReleaseMutex(); }
            }
        }
        async Task Run() {
            GateTests();
            CheckLaunchers();
            Console.WriteLine("WebView2 " + CoreWebView2Environment.GetAvailableBrowserVersionString());
            editor = new Editor(false) { Opacity = 0, ShowInTaskbar = false, WindowState = FormWindowState.Normal };
            editor.ClientSize = new Size(1360,850);
            editor.Show();
            await editor.Loaded.Task;
            await Task.Delay(150);
            Check(await JS("return ready&&!onBoard()") == "True","new editor");
            await Screenshot(editor,"editor");
            await Key("F1",112);
            await JS("$('help').click();await host('preferences')");
            Check(editor.GuideRequests==2, "F1 and Help request the local guide");
            await CheckGuide();
            await Key("KeyB",66,2);
            Check(await JS("return onBoard()") == "True","Ctrl+B");
            Check(await JS("return typeof window.inkHost") == "function","private WebView bridge");
            await Key("F10",121);
            Check(await JS("return $('dialog').open") == "True","F10");
            await Screenshot(editor,"shortcuts");
            await Key("Escape",27);
            await JS("$('boardKeys').click()");
            Check(await JS("return $('winVersion').textContent.includes(" + Json.Encode(Store.Read(Path.Combine(Store.App,"VERSION")).Trim()) + ")")=="True","displayed release version");
            await Key("Enter",13,2);
            Check(await JS("return $('keyProbe').textContent.endsWith('Ctrl+Enter')&&$('winSettings').open&&count()===0")=="True","driver key probe reads Ctrl+Enter without submitting");
            await Key("F10",121);
            Check(await JS("return $('keyProbe').textContent.endsWith('F10')&&$('winSettings').open")=="True","driver key probe reads F10");
            await Key("KeyB",66,2);
            Check(await JS("return $('keyProbe').textContent.endsWith('Ctrl+B')&&onBoard()")=="True","driver key probe reads Ctrl+B without switching");
            await Screenshot(editor,"tablet");
            await JS("$('winGuide').click();await host('preferences')");
            Check(editor.GuideRequests==3,"tablet guide button");
            await JS("$('pressure').click();$('touch').click();$('winDone').click();doc.auto=false;await host('preferences')");
            Check(await JS("return inkPen.ignore({pointerType:'touch'})&&!inkPen.ignore({pointerType:'pen'})&&!inkPen.ignore({pointerType:'mouse'})")=="True","palm rejection setting preserves pen and mouse");
            await JS("document.dispatchEvent(new CompositionEvent('compositionstart',{bubbles:true}))");
            await Key("KeyB",66,2);
            await JS("document.dispatchEvent(new CompositionEvent('compositionend',{bubbles:true}))");
            Check(await JS("return onBoard()")=="True","IME composition suppresses Ctrl+B");
            foreach (string device in new[] { "pen", "mouse" }) {
                int x=device=="pen"?220:480;
                await Ink("mousePressed", x,252,device,.25);
                for (int i=0;i<15;i++) await Ink("mouseMoved",x+i*4,252+i*4,device,.65);
                await Ink("mouseReleased",x+60,312,device,0);
            }
            await Task.Delay(90);
            string ink = await JS("return JSON.stringify(draft())");
            Console.WriteLine(ink.Substring(0,Math.Min(350,ink.Length)));
            Check(await JS("return draft().paths.length===2 && draft().paths.every(p=>p.length>2)")=="True","pen and mouse pointer capture");
            Check(await JS("return draft().widths[0]!==draft().widths[1]")=="True","pen pressure only");
            await Key("KeyZ",90,2);
            Check(await JS("return draft().paths.length")=="1","Ctrl+Z");
            await Key("KeyY",89,2);
            Check(await JS("return draft().paths.length")=="2","Ctrl+Y");
            Check(await JS(@"
const capture=canvas.setPointerCapture
try{
  canvas.setPointerCapture=()=>{}
  const eraser={pointerId:902,pointerType:'pen',button:5,clientX:230,clientY:262,bubbles:true,cancelable:true}
  canvas.dispatchEvent(new PointerEvent('pointerdown',{...eraser,buttons:32}))
  canvas.dispatchEvent(new PointerEvent('pointerup',eraser))
  return draft().paths.length===1&&tool==='pen'&&active===null
}finally{canvas.setPointerCapture=capture}")=="True","pen eraser removes one stroke and restores tip");
            await JS("$('wipe').click();$('code').value='x^2+1';typed()");
            await Screenshot(editor,"board");
            await Key("Enter",13,2);
            Check(await JS("return count()")=="1","Ctrl+Enter");
            await Key("KeyD",68,2);
            Check(await JS("return scratchPad.open")=="True","Ctrl+D");
            editor.Board();
            await Task.Delay(200);
            Check(await JS("return onBoard()&&!scratchPad.open&&count()===1")=="True","board activation keeps work");
            await JS("load(fresh());boardMode(true)");
            var source = Path.Combine(root,"apps/InkTeX/test");
            Check(await JS(File.ReadAllText(Path.Combine(source,"interactions.js")))=="OK","upstream editor interactions");
            await JS("await scratchPad.toggle();await $('sClear').onclick();await scratchPad.toggle();window.testHost=inkHost;window.inkHost=(op,d)=>op==='recognize'?new Promise(done=>setTimeout(()=>done(d.mode==='text'?'极小值':'x-1'),55)):testHost(op,d)");
            Check(await JS(File.ReadAllText(Path.Combine(source,"scratch-flow.js")))=="OK","upstream scratch lasso (mock OCR)");
            await JS("window.inkHost=testHost;load(fresh())");
            await TestLayout();
            await CheckExports();
            await SnapshotTests();
            await CheckTutor();
            await TutorTests();
            await PackagedMcp();
            await CheckRecovery();
            await RouteTests();
            Console.WriteLine("PASSED " + count + " tests");
        }

        async Task CheckGuide() {
            using (var view = new Microsoft.Web.WebView2.WinForms.WebView2 { TabStop=false }) {
                editor.Controls.Add(view);
                view.BringToFront();
                var url=WebWindow.Origin+"guide.html";
                var core=await WebWindow.Create(view,url);
                var loaded=new TaskCompletionSource<bool>();
                core.NavigationCompleted+=(s,e)=>loaded.TrySetResult(e.IsSuccess);
                core.Navigate(url);
                Check(await Task.WhenAny(loaded.Task,Task.Delay(10000))==loaded.Task && await loaded.Task,"offline guide loaded");
                Check(await core.ExecuteScriptAsync(@"document.images.length===7&&[...document.images].every(i=>i.naturalWidth&&i.src.startsWith('data:image/png;'))&&
                      !document.scripts.length&&document.querySelectorAll('h2').length===8&&
                      [...document.links].every(a=>a.protocol==='https:'&&(a.host!=='inksuite.invalid'||document.getElementById(decodeURIComponent(a.hash.slice(1)))))")=="true","guide embedded images and table of contents");
                double dpi=double.Parse(await core.ExecuteScriptAsync("devicePixelRatio"),System.Globalization.CultureInfo.InvariantCulture);
                foreach (var width in new[]{1160,375}) {
                    view.Size=new Size((int)(width*dpi),(int)(800*dpi));
                    await Task.Delay(200);
                    Check(await core.ExecuteScriptAsync("document.documentElement.scrollWidth<=innerWidth+1")=="true","guide layout "+width);
                    using (var file=File.Create(PathIn("guide-"+width+".png")))
                        await core.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,file);
                }
                editor.Controls.Remove(view);
                editor.Web.Focus();
            }
        }

        async Task CheckExports() {
            var path = Path.Combine(root,"apps/InkTeX/work/sum.png");
            var bytes = Convert.ToBase64String(File.ReadAllBytes(path));
            var png = new Map { {"png",bytes}, {"mode","math"} };
            var first = Stopwatch.StartNew();
            string text = await editor.Recognize(png);
            Console.WriteLine("Cold OCR {0} ms",first.ElapsedMilliseconds);
            Check(text=="X+1","packaged ONNX " + text);
            first.Restart();
            text = await editor.Recognize(png);
            Console.WriteLine("Warm OCR {0} ms",first.ElapsedMilliseconds);
            Check(text=="X+1","repeated OCR");
            string zh = await JS(@"return await readInk({type:'text',paths:[
                [[100,150],[101,218]],[[101,151],[189,150],[187,218]],
                [[102,215],[187,214]],[[143,119],[144,249]]]},false)");
            Console.WriteLine("Handwriting output " + zh);
            Check(zh=="中","Windows recognizer");
            string mixed = await JS(@"const p=[[[100,150],[101,218]],[[101,151],[189,150],[187,218]],[[102,215],[187,214]],[[143,119],[144,249]]]
                const paths=[...p,...p.map(a=>a.map(([x,y])=>[x+130,y]))]
                return await readInk({type:'math',paths},true,true)");
            Console.WriteLine("Mixed output " + mixed);
            Check(mixed.Contains(@"\text{"),"mixed handwriting span mapping");
            double scale=Convert.ToDouble(await Eval(editor,"return devicePixelRatio"));
            editor.ClientSize=new Size((int)(1210*scale),(int)(805*scale));
            await JS("boardMode(false);load(sample())");
            await Task.Delay(200);
            await Screenshot(editor,"sample-ui");
            string doc = await JS("return JSON.stringify(doc)");
            await editor.ExportTo("json",doc,PathIn("有空格 作业.json"));
            Check(doc==Store.Read(PathIn("有空格 作业.json")), "UTF-8 JSON round trip");
            var sample = await JS("const d=clone(doc); for(const q of d.questions)for(const b of q.blocks)if(b.type==='math')b.body=alignMath(b.text);return JSON.stringify({format:'pdf',doc:d})");
            await editor.ExportTo("tex",sample.Replace("\"pdf\"","\"tex\""),PathIn("main.tex"));
            var tex = File.ReadAllText(PathIn("main.tex"));
            Check(tex.Contains("导数与切线") && tex.Contains(@"\begin{tikzpicture}"),"packaged TeX");
            await editor.ExportTo("pdf",sample,PathIn("sample.pdf"));
            string many = await JS("const d=clone(doc);d.questions=Array.from({length:22},(_,i)=>({...d.questions[i%2],title:'第 '+(i+1)+' 题'}));for(const q of d.questions)for(const b of q.blocks)if(b.type==='math')b.body=alignMath(b.text);return JSON.stringify({format:'pdf',doc:d})");
            await editor.ExportTo("pdf",many,PathIn("long.pdf"));
            foreach (var file in new[]{"sample.pdf","long.pdf"}) {
                var data = Encoding.ASCII.GetString(File.ReadAllBytes(PathIn(file)));
                int pages = Regex.Matches(data,@"/Type\s*/Page\b").Count;
                Check(data.StartsWith("%PDF") && (file=="long.pdf"?pages>1:pages==1), file+" pages="+pages);
            }
            Store.Write(PathIn("guard.pdf"),"keep");
            try {
                string broken=await JS("return JSON.stringify({doc:{meta:{},questions:[{title:'例',blocks:[{type:'math',body:'\\\\badmacro'}]}]}})");
                await editor.ExportTo("pdf",broken,PathIn("guard.pdf"));
            } catch(UserError) {}
            Check(Store.Read(PathIn("guard.pdf"))=="keep","failed export preserves destination");
            Check(Store.Read(Path.Combine(Store.Root,"draft.json"))==doc && File.Exists(Path.Combine(Store.Root,"draft.json.bak")), "atomic save and backup");
        }
        async Task CheckTutor() {
            tutor = new Tutor(()=>editor,()=>{}) { Opacity=0,ShowInTaskbar=false,TopMost=false };
            editor.Stroke+=tutor.Ink; editor.ScratchVisibility+=tutor.Visibility;
            tutor.Show();
            await tutor.Loaded.Task;
            await Task.Delay(350);
            await Screenshot(tutor,"tutor-start");
            await Eval(tutor,"$('guide').click();await inkHost('status')");
            Check(tutor.GuideRequests==1,"tutor setup guide button");
            Check((bool)await Eval(tutor,"return $('settings').open&&$('choice').value==='local'"), "first launch private");
            foreach (string choice in new[] { "subscription", "api" }) {
                await Eval(tutor,"$('choice').value='"+choice+"';choose()");
                Check((bool)await Eval(tutor,"return !$('"+choice+"').hidden&&!$('key').value&&$('settings').scrollWidth<=$('settings').clientWidth+1"),"guide screenshot "+choice+" contains no key or overflow");
                await Screenshot(tutor,"tutor-"+choice);
            }
            await Eval(tutor,"await inkHost('configure',{mode:'local'});$('settings').close()");
            await tutor.Ask("为什么要换元？",false);
            Check(Directory.GetFiles(Path.Combine(Store.Tutor,"questions"),"*.txt").Length==1, "local question");
            bool blocked = false;
            try { await tutor.Ask("",true); } catch(UserError) { blocked=true; }
            Check(blocked,"closed scratch blocks capture");
            await JS("await scratchPad.toggle()");
            await Task.Delay(100);
            await Screenshot(editor,"scratch");
            await tutor.Ask("",true);
            Check(Directory.GetFiles(Path.Combine(Store.Tutor,"reviews"),"*.png").Length==1,"only scratch PNG queued");
            Check(Directory.GetFiles(Path.Combine(Store.Tutor,"reviews"),"*.stamp").Length==1, "manual frame carries saved ink revision");
            await tutor.Ask("",true);
            Check(Directory.GetFiles(Path.Combine(Store.Tutor,"reviews"),"*.png").Length==1,"merge duplicate within half-second");
            Store.Write(Path.Combine(Store.Tutor,"notes.json"),Json.Encode(new { items = new [] {
                new {title="验证",body=@"试试 \(\frac{1}{x}\) 。<img onerror=alert(1)>"} } }));
            await Task.Delay(800);
            Check((bool)await Eval(tutor,"return !!document.querySelector('main .katex')&&!document.querySelector('main img')"), "safe KaTeX tutor history");
            await Screenshot(tutor,"tutor");
            var k = "fictional-readback-only";
            await Eval(tutor,"await inkHost('configure',{mode:'api',model:'test-model',key:'"+k+"'})");
            Check(!File.ReadAllText(Path.Combine(Store.Root,"settings.json")).Contains(k) && Store.Settings.Str("protectedKey")!="","DPAPI storage");
            await Eval(tutor,"await inkHost('configure',{mode:'local',remove:true})");
            Check(Store.Settings.Str("protectedKey")=="", "key deletion");
        }
        async Task CheckRecovery() {
            tutor.Dispose(); tutor = null;
            editor.Dispose();
            string draft = Path.Combine(Store.Root, "draft.json"), pad = Path.Combine(Store.Root, "scratch.json");
            string good = Store.Read(PathIn("有空格 作业.json"));
            string writing = Store.Read(pad);
            Store.Write(draft + ".bak", good);
            Store.Write(draft, new byte[] { 0xff, 0x80, 0xc0 });
            Store.Write(pad + ".bak", writing);
            Store.Write(pad, "{truncated");
            editor = new Editor(false) { Opacity = 0, ShowInTaskbar = false };
            editor.Show();
            await editor.Loaded.Task;
            Check(await JS("return ready&&doc.meta.title==='导数与切线'&&$('dialog').open")=="True","invalid UTF-8 draft recovered");
            await JS("$('agree').click();await scratchPad.toggle()");
            Check(await JS("return scratchPad.open&&JSON.parse(scratchPad.serialize()).strokes.length>0")=="True","truncated scratch restored");
            string folder = Path.Combine(Store.Root, "Recovery");
            Check(File.ReadAllBytes(Directory.GetFiles(folder,"draft-*.json")[0]).Length==3 &&
                  Store.Read(Directory.GetFiles(folder,"scratch-*.json")[0])=="{truncated","original damaged files retained");
            editor.Close();
            for(int i=0;i<50&&!editor.IsDisposed;i++) await Task.Delay(80);
            Check(editor.IsDisposed && Store.Read(draft)==good && Store.Read(draft+".bak")==good &&
                  Store.Read(pad+".bak")==writing, "recovery survives normal exit without replacing the valid backup");
            Store.Write(draft,"");
            Store.Write(draft + ".bak","not valid");
            editor = new Editor(false) { Opacity = 0, ShowInTaskbar = false };
            editor.Show();
            await editor.Loaded.Task;
            Check(await JS("return ready&&!count()&&$('dialog').open")=="True", "invalid primary and backup allow a fresh document");
            await JS("$('agree').click();$('title').value='新作业';$('title').dispatchEvent(new Event('input'));await host('preferences')");
            Check(Store.Read(draft).Contains("新作业") && Directory.GetFiles(folder, "draft-*.json.bak").Length==2,
                  "safe autosave after failed recovery");
        }
        protected override async void OnShown(EventArgs e) {
            base.OnShown(e);
            try { await Run(); }
            catch (Exception ex) {
                Console.Error.WriteLine(ex);
                Environment.ExitCode = 1;
            }
            try {
                if (Environment.ExitCode != 0 && editor != null && editor.Core != null)
                    try { await Screenshot(editor,"failure"); } catch {}
            } finally {
                if (tutor!=null) tutor.Dispose();
                if (editor!=null) editor.Dispose();
                Close();
            }
        }
    }
}
