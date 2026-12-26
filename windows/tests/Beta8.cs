using System;
using System.IO;
using System.Text;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Collections.Generic;

namespace InkSuite {
    using Map = Dictionary<string,object>;
    internal sealed partial class Smoke {
        async Task SnapshotTests() {
            await Key("KeyH",72,10);
            Check(await JS("return $('winHistory').open&&!$('historyDraft').disabled")=="True","Ctrl+Shift+H opens snapshot selector");
            await Screenshot(editor,"snapshots");
            // The OS chooser is the only substituted part. Use the real validators, confirmation and disk store.
            await JS(@"$('historyCancel').click()
window.fileAPI=window.inkHost
window.inkHost=(op,d)=>op==='history'?Promise.resolve(window.restoreData):window.fileAPI(op,d)
window.restoreData=JSON.stringify({...sample(),meta:{...sample().meta,title:'恢复练习'}})
window.pendingRestore=window.recoverInk('draft')");
            await Task.Delay(120);
            Check(await JS("return $('dialog').open&&doc.meta.title==='导数与切线'")=="True","recovery waits for explicit confirmation");
            await JS("$('cancel').click();await window.pendingRestore");
            Check(await JS("return doc.meta.title")=="导数与切线","cancel does not replace current document");
            await JS("window.pendingRestore=recoverInk('draft')");
            await Task.Delay(100);
            await JS("$('agree').click();await window.pendingRestore;await host('preferences')");
            string file=Path.Combine(Store.Root,"draft.json");
            Check(Store.Read(file).Contains("恢复练习") && Directory.GetFiles(Store.ArchiveDir(file),"Ink-*.json")
                .Any(f=>Store.Read(f).Contains("导数与切线")),"pre-replacement worksheet is recoverable");
            await JS("window.restoreData='{bad';window.pendingRestore=recoverInk('draft')");
            await Task.Delay(100);
            Check(await JS("return $('dialog').open&&doc.meta.title==='恢复练习'")=="True","invalid snapshot cannot replace the draft");
            await JS("$('agree').click();await window.pendingRestore;await scratchPad.toggle()");
            await Task.Delay(200);
            await JS(@"window.writing=scratchPad.serialize();const data=JSON.parse(window.writing)
if(!data.viewport?.width||!data.strokes.length)throw Error('need a saved viewport')
window.restoreData=JSON.stringify({...data,size:4.4})
window.pendingRestore=recoverInk('scratch')");
            await Task.Delay(120);
            await JS("$('agree').click();await window.pendingRestore;await host('preferences')");
            string pad=Path.Combine(Store.Root,"scratch.json");
            Check(Json.Parse(Store.Read(pad)).Number("size")==4.4 && Directory.GetFiles(Store.ArchiveDir(pad)).Length>0,
                "scratch checkpoint restores ink and width");
            Check(await JS(@"const s=JSON.parse(scratchPad.serialize())
scratchPad.markInitial(true)
return s.viewport.width>0&&s.viewport.height>0&&!!scratchPad.visibleInk()&&!scratchPad.visibleInk(true)")=="True",
                "private automatic excludes strokes from before this session");
            await JS("window.inkHost=fileAPI;scratchPad.markInitial(false);await scratchPad.toggle();load(sample());await host('preferences')");
        }

        async Task<bool> Panel(string script) {
            return (bool)await Eval(tutor,script);
        }
        async Task TutorTests() {
            Check(await Panel("return $('choice').options.length===9 && !$('ask').disabled"),"nine modes and usable question button");
            Check(await Panel(@"await settings()
$('choice').value='deepseek';choose()
$('key').value='throwaway-value'
const a=$('model').value==='deepseek-flash'
$('choice').value='gemini';choose()
return a&&!$('key').value&&$('model').value==='gemini-helium'"),"switching providers never carries over a typed key");
            await Eval(tutor,"$('choice').value='agy';choose()");
            await Eval(tutor,"say('')");
            await Screenshot(tutor,"tutor-agy");
            await Eval(tutor,"$('choice').value='mcp';choose()");
            Check(await Panel("return !$('mcp').hidden&&$('api').hidden&&$('pairing').maxLength===10"),"MCP pairing controls");
            await Screenshot(tutor,"tutor-mcp");
            await Eval(tutor,"$('settings').close()");
            var auth=new Providers();
            foreach (var mode in new[]{"api","deepseek","gemini"}) {
                auth.Configure(new Map{{"mode",mode},{"model","study-demo-"+mode},{"key","synthetic-only-"+mode}});
            }
            string disk=Store.Read(Path.Combine(Store.Root,"settings.json"));
            Check(!disk.Contains("synthetic-only-") && !Json.Encode(auth.PublicSettings()).Contains("synthetic-only-"),
                "separate encrypted keys stay out of the UI");
            bool correct=true;
            foreach(var mode in new[]{"api","deepseek","gemini"}) {
                auth.Configure(new Map{{"mode",mode},{"model","study-demo-"+mode}});
                correct &= auth.Prepare().Str("key")=="synthetic-only-"+mode;
            }
            Check(correct,"saved API secrets are provider-specific");
            auth.Configure(new Map{{"mode","gemini"},{"remove",true}});
            Check(auth.Mode=="local" && Store.Settings.Str("geminiProtectedKey")=="" && Store.Settings.Str("deepseekProtectedKey")!="",
                "selective deletion also disables the deleted service");
            bool denied=false;
            try { auth.Configure(new Map{{"mode","gemini"},{"model","gemini-helium"},{"key","sk-fake-mismatch"}}); }
            catch(UserError){denied=true;}
            Check(denied && auth.Mode=="local","reject likely cross-provider key");
            var mcp=auth.MCP("antigravity");
            Check(mcp.Contains("ink_mcp.py")&&mcp.Contains("antigravity")&&!mcp.Contains("synthetic")&&!mcp.Contains("protectedKey"),
                "generated stdio configuration contains no key");
            await Eval(tutor, "await call('configure',{mode:'api',model:'gpt-5.4-mini'});await $('study').onclick()");
            Check(await Panel("return $('lessonDialog').open && !$('attach').checked && $('policy').value==='balanced'"),
                "no automatic attachment and balanced defaults");
            await Eval(tutor,@"$('lessonTitle').value='导数与切线'
$('problem').value='求 y = x² 在 x = 1 处的切线。'
$('goal').value='写出切线方程'
$('constraints').value='使用导数的定义'
$('style').selectedIndex=1;$('attach').checked=true");
            var normal=tutor.ClientSize;
            double scale=Convert.ToDouble(await Eval(tutor,"return devicePixelRatio"));
            tutor.ClientSize=new Size((int)(444*scale),(int)(750*scale));
            await Screenshot(tutor,"tutor-study");
            await Eval(tutor,"$('usageTab').click()");
            Check(await Panel("return $('book').hidden&&!$('usagePanel').hidden"),"switch to usage without losing lesson form");
            await Screenshot(tutor,"tutor-usage");
            tutor.ClientSize=normal;
            await Eval(tutor,"await $('saveStudy').onclick()");
            Check(await Panel("return !$('lessonDialog').open&&state.attached==='导数与切线'&&!$('attached').hidden"),"explicit lesson attachment");
            var sent=new List<Map>();
            tutor.MockRequest=req=>{
                sent.Add(req);
                return Task.FromResult(new Map{{"ok",true},{"step","step-"+sent.Count},{"correction",true}});
            };
            for(int i=1;i<=7;i++)await tutor.Ask("问题 "+i,false);
            Check(sent.Count==7 && sent.All(x=>x.ContainsKey("lesson")&&!x.ContainsKey("png")&&x.Str("mode")=="api") &&
                  ((Map)sent[0]["lesson"]).Str("方法限制")=="使用导数的定义","lessons accompany text without attaching images");
            var saved=Json.Decode<Notebook.Lesson[]>(Store.Read(Path.Combine(Store.Tutor,"lessons.json")));
            Check(saved.Length==1 && saved[0].steps.Count==5 && saved[0].steps[0].Contains("step-3") &&
                saved[0].steps.Last().Contains("step-7"), "five most recent progress summaries");
            Check(new Notebook(Store.Tutor).Current==null,"reopening notebook never re-enables context sharing");
            await Eval(tutor,"await call('vote',{accepted:true});await $('study').onclick()");
            Check(await Panel(@"$('lessons').value='';$('lessons').onchange();return !$('attach').checked&&study.activity.daily.accepted===1&&study.activity.daily.manual===7"),
                 "switching lessons resets permission and usage is recorded");
            await Eval(tutor,"$('cancelStudy').click();await settings();$('settings').close()");
            Check(await Panel("return !state.attached"),"opening AI settings detaches the lesson");
            string stats=Store.Read(Path.Combine(Store.Tutor,"activity.json"));
            Check(!stats.Contains("问题")&&!stats.Contains("step-")&&!stats.Contains("synthetic-")&&!stats.Contains("base64"),"statistics contain no lesson or provider content");


            await Eval(tutor,"await call('start',{confirmed:true})");
            Check(await Panel("return state.automatic&&state.remaining===15"),"explicit automatic consent");
            await Eval(tutor,"await call('stop')");
            var first=new TaskCompletionSource<Map>();
            var outgoing=new List<Map>();
            tutor.MockRequest=req=>{
                outgoing.Add(req);
                return outgoing.Count==1 ? first.Task : Task.FromResult(new Map{{"ok",true}});
            };
            var pending=tutor.Ask("第一条",false);
            var later=tutor.Ask("第二条",false);
            denied=false;
            try {await tutor.Ask("第三条",false);}catch(UserError){denied=true;}
            Check(!later.IsCompleted && denied && outgoing.Count==1,"one priority manual request may wait");
            first.SetResult(new Map{{"ok",true}});
            await Task.WhenAll(pending,later);
            Check(outgoing.Count==2 && outgoing[1].Str("text")=="第二条"&&!outgoing[1].ContainsKey("lesson"),
                "single queued dispatch and no detached context");
            first=new TaskCompletionSource<Map>();outgoing.Clear();
            pending=tutor.Ask("等待",false);
            later=tutor.Ask("",true);
            await Task.Delay(200);
            await JS("await scratchPad.toggle();await host('preferences')");
            denied=false;
            try {await later;} catch(UserError){denied=true;}
            first.SetResult(new Map{{"ok",true}});await pending;
            Check(denied && outgoing.Count==1,"closing scratch discards a waiting image");
            await JS("await scratchPad.toggle();await host('preferences')");
            first=new TaskCompletionSource<Map>();outgoing.Clear();
            pending=tutor.Ask("模拟限流",false);
            later=tutor.Ask("不重发",false);
            first.SetException(new UserError("模拟失败"));
            int failures=0;
            try {await pending;}catch(UserError){failures++;}
            try {await later;}catch(UserError){failures++;}
            Check(failures==2 && outgoing.Count==1,"failure never replays pending request");
            await Eval(tutor,"await call('status')");
            Check(await Panel("return !$('backup').hidden&&!state.automatic&&state.mode==='api'"),
                "OpenAI failure offers manual Antigravity setup without switching");
            tutor.MockRequest=req=>{throw new UserError("模拟限流");};
            Check(await Panel(@"$('question').value='保留这次问题';await $('ask').onclick()
return $('question').value==='保留这次问题'&&!$('ask').disabled"),"retain question after error");
            await Eval(tutor,"await settings('agy')");
            Check(await Panel("return $('choice').value==='agy'&&state.mode==='api'&&!$('key').value"),
                "explicit fallback screen does not send or migrate secrets");
            await Eval(tutor,"$('settings').close();await call('configure',{mode:'local',remove:true})");
            var size=tutor.ClientSize;
            tutor.MinimumSize=new Size(0,0);
            foreach(var dim in new [] { new Size(350,360),new Size(425,580),new Size(610,780) }) {
                double dpi=Convert.ToDouble(await Eval(tutor,"return devicePixelRatio"));
                tutor.ClientSize=new Size((int)(dim.Width*dpi),(int)(dim.Height*dpi));
                await Task.Delay(120);
                Check(await Panel(@"await settings()
const ok=Array.from($('choice').options).every(opt=>{
  $('choice').value=opt.value;choose()
  return $('settings').scrollWidth<=$('settings').clientWidth+1
})
$('settings').close()
await $('study').onclick()
const fits=$('lessonDialog').scrollWidth<=$('lessonDialog').clientWidth+1
$('cancelStudy').click()
return ok&&fits&&document.documentElement.scrollWidth<=innerWidth+1"),"tutor fitting at "+dim.Width);
            }
            tutor.ClientSize=size;
        }

        static void Restrict(string path, bool folder) {
            var user = WindowsIdentity.GetCurrent().User;
            FileSystemSecurity acl = folder ? (FileSystemSecurity)new DirectorySecurity() : new FileSecurity();
            acl.SetOwner(user);
            acl.SetAccessRuleProtection(true,false);
            var flags = folder ? InheritanceFlags.ContainerInherit|InheritanceFlags.ObjectInherit : InheritanceFlags.None;
            acl.SetAccessRule(new FileSystemAccessRule(user,FileSystemRights.FullControl,flags,PropagationFlags.None,AccessControlType.Allow));
            if (folder) Directory.SetAccessControl(path,(DirectorySecurity)acl);
            else File.SetAccessControl(path,(FileSecurity)acl);
        }
        async Task RouteTests() {
            string home=LocalBridge.Root, registration=LocalBridge.ConfigFile;
            string one=Path.Combine(home,"chat-one"),two=Path.Combine(home,"chat-two");
            Directory.CreateDirectory(home);Restrict(home,true);
            Directory.CreateDirectory(one);Directory.CreateDirectory(two);
            string json=Json.Encode(new { schema=1, installation=Store.App.TrimEnd('\\'),library="InkSuite",sessionRoot=home,switchRoot=home,
                profiles=new [] { new {key="one",title="数学练习",folder=one},new {key="two",title="第二对话",folder=two} } });
            Store.Write(registration,json);Restrict(registration,false);
            var route=new LocalBridge();
            Check(route.Enabled&&!route.Blocked&&route.Target==null,"registered installation waits for a selection");
            route.Choose("one",route.Epoch,false);
            int old=route.Epoch;
            route.Choose("two",old,false);
            bool denied=false;
            try { using(route.Lease(old)){} } catch(UserError){denied=true;}
            Check(denied,"stale conversation tickets denied");
            denied=false;
            try {using(route.Lease(route.Epoch,true)){} }catch(UserError){denied=true;}
            Check(denied,"private route cannot initiate service calls");
            tutor=new Tutor(()=>editor,()=>{}){Opacity=0,ShowInTaskbar=false,TopMost=false};
            tutor.Show();await tutor.Loaded.Task;await Task.Delay(150);
            Check(await Panel("return !$('route').hidden&&$('ask').disabled&&!$('settings').open"),"no question before choosing conversation");
            Check(await Panel(@"$('route').click();$('routeList').value='one';await $('routeOK').onclick()
return state.route.target==='one'&&!$('ask').disabled&&!$('question').disabled&&$('setup').disabled"),
                "beta.8 select conversation immediately enables question");
            await Eval(tutor,"$('question').value='一号问题';await $('ask').onclick();$('question').value='一号草稿'");
            Check(Directory.GetFiles(Path.Combine(one,"questions"),"*.txt").Length==1&&!Directory.Exists(Path.Combine(two,"questions")),
                "manual question goes exclusively to selected profile");
            Check(await Panel(@"$('route').click();$('routeList').value='two';await $('routeOK').onclick()
return state.route.target==='two'&&!$('ask').disabled&&!$('question').value&&items.length===0"),"separate compose draft and history");
            Check(await Panel(@"$('route').click();$('routeList').value='one';await $('routeOK').onclick()
return $('question').value==='一号草稿'&&!$('ask').disabled"),"restore correct compose draft");
            string generation=Guid.NewGuid().ToString("N");
            string pulse=Path.Combine(two,"pulse"),owner=Path.Combine(home,"session.json");
            Store.Write(owner,Json.Encode(new {schema=1,owner="two",generation,automatic=false}));
            Store.Write(pulse,"ready");
            await Task.Delay(650);
            Check(await Panel("return state.route.bound&&state.route.target==='two'&&$('route').disabled&&!$('ask').disabled&&$('auto').disabled"),
                "active manual-only conversation binds the panel");
            // The harness only substitutes foreground focus. Preserve actual ink, timer, worker and storage behavior.
            editor.TestForeground=true;
            editor.Stroke+=tutor.Ink;editor.ScratchVisibility+=tutor.Visibility;
            await JS("if(!scratchPad.open)await scratchPad.toggle();await host('preferences')");
            Store.Write(owner,Json.Encode(new {schema=1,owner="two",generation,automatic=true}));
            await Task.Delay(700);
            Check(await Panel("return state.route.allowsAuto&&state.scratch&&!$('auto').disabled&&!state.automatic"),
                "only an explicitly enabled conversation offers automatic review");
            await Eval(tutor,@"await $('study').onclick();$('policy').value='practice';$('lessonTitle').value='本次练习'
$('attach').checked=true;await $('saveStudy').onclick();await call('start',{confirmed:true})");
            await JS(@"const pad=$('scratchCanvas'),pos=pad.getBoundingClientRect(),orig=pad.setPointerCapture
pad.setPointerCapture=()=>{}
try{
 $('sPen').click()
 for(const [n,t] of ['pointerdown','pointermove','pointerup'].entries()){
   pad.dispatchEvent(new PointerEvent(t,{bubbles:true,button:0,buttons:t==='pointerup'?0:1,pointerId:7,
      pointerType:'pen',pressure:.45,clientX:pos.left+220+n*12,clientY:pos.top+160+n*5}))
 }
}finally{pad.setPointerCapture=orig}
await host('preferences')");
            string cand=Path.Combine(two,"candidate.json");
            await Task.Delay(1000);
            Check(!File.Exists(cand),"nothing queued before five-second pause");
            for(int i=0;i<66&&!File.Exists(cand);i++)await Task.Delay(100);
            Check(File.Exists(cand)&&!File.Exists(Path.Combine(one,"candidate.json")),"real five-second timer posts to selected profile");
            var candidate=Json.Parse(Store.Read(cand));
            string hint=Encoding.UTF8.GetString(Convert.FromBase64String(candidate.Str("context")));
            Check(candidate.Str("generation")==generation&&candidate.Str("source").Length==64&&
                candidate.Str("png").StartsWith("iVBOR")&&hint.Contains("本次练习"),"candidate retains source fingerprint, viewport and authorized context");
            var image=(await editor.Frame(true,true)).Str("png");
            Check(image==candidate.Str("png")&&image!=(await editor.Frame()).Str("png"),"only newly drawn ink enters candidate");
            await Eval(tutor,"await call('stop')");
            Check(!File.Exists(cand),"stopping local automatic withdraws candidate");
            var eventPath=Path.Combine(two,"events","sample.json");
            var reply=Json.Encode(new {id="sample-1",status="posted",automatic=true,correction=true,seconds=1.2,
                lesson=Json.Parse(hint).Str("id"),question="",summary="检查第一行"});
            Store.Write(eventPath,reply);
            await Task.Delay(700);
            Store.Write(eventPath,reply);
            await Task.Delay(700);
            Check(!File.Exists(eventPath)&&Store.Read(Path.Combine(two,"lessons.json")).Contains("检查第一行")&&
                Json.Decode<Activity.Record>(Store.Read(Path.Combine(two,"activity.json"))).daily.finished==1,"local reply is recorded exactly once");
            editor.TestForeground=false;
            Store.Write(Path.Combine(one,"pulse"),"conflict");
            await Task.Delay(680);
            Check(await Panel("return state.route.blocked&&$('ask').disabled&&$('look').disabled"),"ambiguous ownership suspends delivery");
            File.Delete(Path.Combine(one,"pulse"));File.Delete(pulse);File.Delete(owner);
            await Task.Delay(650);
            Check(await Panel("return !state.route.bound&&!state.route.target&&$('ask').disabled"),"end of lease requires fresh choice");
            Check(await Panel(@"$('route').click();$('routeList').value='standard';$('routeList').onchange();await $('routeOK').onclick()
return !state.route.blocked&&!$('ask').disabled&&!$('setup').disabled&&!$('question').value"),"returning to general mode enables questions without carrying over private drafts");
            Store.Write(registration,json.Replace("chat-two","chat-unsafe"));
            await Task.Delay(620);
            Check(await Panel("return state.route.blocked && $('ask').disabled"),"changed registration fails closed");
            tutor.Dispose();tutor=null;
        }
    }
}
