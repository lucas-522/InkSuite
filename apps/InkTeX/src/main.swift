import Cocoa
import CryptoKit
import WebKit
import Carbon.HIToolbox
import Vision
import UniformTypeIdentifiers

struct Issue: LocalizedError {
    var message:String
    init(_ s:String){message=s}
    var errorDescription:String? { message }
}
let fm=FileManager.default
let resources=Bundle.main.resourceURL!
let support=fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("InkSuite",isDirectory:true)
let strokeURL=support.appendingPathComponent("scratch.stroke")
let visibleURL=support.appendingPathComponent("scratch.pid")
let scratchURL=support.appendingPathComponent("scratch.json")
let draft=support.appendingPathComponent("draft.json")

func runPython(_ file:String, _ input:Data, _ dir:URL, originalSymbols:Bool=false)throws -> [String:Any] {
    let proc=Process(),pipe=Pipe()
    let dataFile=dir.appendingPathComponent("payload")
    try input.write(to:dataFile)
    let handle=try FileHandle(forReadingFrom:dataFile)
    defer {try? handle.close()}
    let python=resources.appendingPathComponent("python/bin/python3.13")
    guard fm.isExecutableFile(atPath:python.path) else {throw Issue("缺少内置运行环境，请重新安装 InkSuite。")}
    proc.executableURL=python
    proc.environment=["HOME":NSHomeDirectory(),"PATH":"/usr/bin:/bin","LANG":"en_US.UTF-8"]
    proc.arguments=["-I","-B",resources.appendingPathComponent(file+".py").path] + (originalSymbols ? ["--original-symbols"] : [])
    proc.currentDirectoryURL=dir
    proc.standardInput=handle
    proc.standardOutput=pipe
    proc.standardError=FileHandle.nullDevice
    try proc.run()
    let data=pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    guard proc.terminationStatus==0, let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any] else{throw Issue("本机处理失败，请检查应用资源。原笔迹已保留。")}
    if let message=obj["error"] as? String{throw Issue(message)}
    return obj
}
func scans(_ s:String)throws -> [VNRecognizedText] {
    guard let bytes=Data(base64Encoded:s),let image=NSBitmapImageRep(data:bytes)?.cgImage else{throw Issue("无法读取手写图像")}
    let request=VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages=["zh-Hans","en-US"]
    request.usesLanguageCorrection=true
    request.customWords=["极大值","极小值","最大值","最小值","单调递增","单调递减","极大值点","极小值点","驻点","拐点","切线","导数","定义域","值域"]
    try VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
    return (request.results ?? []).compactMap{$0.topCandidates(1).first}
}
func chinese(_ s:String)throws -> String {
    let text=try scans(s).map{$0.string}.joined(separator:"\n")
    if text.isEmpty{throw Issue("没读出中文，请写大一点，或直接在右侧输入。")}
    return text
}
// Pass Han spans, not formula guesses, to the local mathematical recognizer.
// inkPNG uses a 2x raster with a 32px border. Vision's origin is bottom-left.
func hanSpans(_ png:String)throws -> [[String:Any]] {
    var result=[[String:Any]]()
    let pattern=try NSRegularExpression(pattern:#"[\p{Han}]{2,}"#)
    for candidate in try scans(png) {
        let s=candidate.string
        for match in pattern.matches(in:s,range:NSRange(s.startIndex...,in:s)){
            guard let range=Range(match.range,in:s),
                  let box=try candidate.boundingBox(for:range)?.boundingBox else{continue}
            let text=String(s[range])
            let rect=[(box.minX*1984-32)/2,((1-box.maxY)*1024-32)/2,
                      (box.maxX*1984-32)/2,((1-box.minY)*1024-32)/2]
            result.append(["word":text,"box":rect])
        }
    }
    return result
}
// Dispatch only the dedicated function keys in this window. No global key monitor.
final class WritingWindow: NSWindow {
    private static let tabletKeys: [Int:String] = [
        kVK_F10:"F10",kVK_F13:"F13",kVK_F14:"F14",kVK_F15:"F15",kVK_F16:"F16",
        kVK_F17:"F17",kVK_F18:"F18",kVK_F20:"F20"
    ]
    override func sendEvent(_ event:NSEvent) {
        if event.type == .magnify, isKeyWindow, attachedSheet == nil, let editor=contentView as? WKWebView {
            let p=editor.convert(event.locationInWindow,from:nil)
            let y=editor.isFlipped ? p.y : editor.bounds.height-p.y
            editor.evaluateJavaScript("window.scratchMagnify?.(\(p.x),\(y),\(event.magnification))")
            return
        }
        if event.type == .keyDown, isKeyWindow, attachedSheet == nil,
           event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty,
           let key=Self.tabletKeys[Int(event.keyCode)],let editor=contentView as? WKWebView {
            if !event.isARepeat { editor.evaluateJavaScript("window.tabletKey?.('\(key)')") }
            return
        }
        super.sendEvent(event)
    }
}
class App:NSObject,NSApplicationDelegate,WKScriptMessageHandlerWithReply,WKNavigationDelegate,NSWindowDelegate {
    var printJob:PrintComposer?
    var startOnBoard=CommandLine.arguments.contains("--board")
    @objc func showBoard(_ event:Notification) {
        startOnBoard=true
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        web.evaluateJavaScript("window.openInkBoard?.()")
    }
    @objc func tutor() {
        let url=Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("InkTutor.app")
        NSWorkspace.shared.openApplication(at:url,configuration:NSWorkspace.OpenConfiguration()){ _,error in
            if error != nil {
                DispatchQueue.main.async {
                    self.web.evaluateJavaScript("toast('请把 InkTutor 与 InkTeX 放在同一个文件夹')")
                }
            }
        }
    }
    var window:NSWindow!
    var web:WKWebView!
    let queue=DispatchQueue(label:"InkTeX.worker",qos:.userInitiated)
    func applicationDidFinishLaunching(_ notification:Notification){
        try? fm.removeItem(at:strokeURL)
        try? fm.removeItem(at:visibleURL)
        let menu=NSMenu()
        func submenu(_ title:String,_ entries:[(String,Selector,String)]) {
            let mainItem=menu.addItem(withTitle:title,action:nil,keyEquivalent:"")
            let sub=NSMenu(title:title)
            for (label,action,key) in entries{
                let item=sub.addItem(withTitle:label,action:action,keyEquivalent:key)
                if action == #selector(command(_:)) || action == #selector(tutor){item.target=self}
            }
            mainItem.submenu=sub
        }
        submenu("InkTeX",[("关于 InkTeX",#selector(orderFrontStandardAboutPanel(_:)),""),("隐藏",#selector(NSApplication.hide(_:)),"h"),("退出 InkTeX",#selector(NSApplication.terminate(_:)),"q")])
        submenu("文件",[("新建作业",#selector(command(_:)),"n"),("打开草稿",#selector(command(_:)),"o"),("保存副本",#selector(command(_:)),"s"),("导出 PDF",#selector(command(_:)),"p"),("关闭窗口",#selector(NSWindow.performClose(_:)),"w")])
        submenu("编辑",[("撤销",Selector(("undo:")),"z"),("重做",Selector(("redo:")),"Z"),("剪切",#selector(NSText.cut(_:)),"x"),("复制",#selector(NSText.copy(_:)),"c"),("粘贴",#selector(NSText.paste(_:)),"v"),("全选",#selector(NSText.selectAll(_:)),"a")])
        submenu("视图",[("切换大黑板",#selector(command(_:)),"b"),("草稿本",#selector(command(_:)),"d"),("放大草稿",#selector(command(_:)),"="),("缩小草稿",#selector(command(_:)),"-"),("草稿显示全部",#selector(command(_:)),"0"),("M6 按键速查",#selector(command(_:)),"/")])
        UserDefaults.standard.register(defaults:["preferLatinX":true])
        let recognitionMenu=NSMenu(title:"识别")
        let pref=recognitionMenu.addItem(withTitle:"优先识别小写 x（x / χ）",action:#selector(changeXPreference(_:)),keyEquivalent:"")
        pref.target=self
        pref.state=UserDefaults.standard.bool(forKey:"preferLatinX") ? .on : .off
        pref.toolTip="只影响新识别的公式。需要手写希腊字母 χ 时，取消勾选。"
        menu.addItem(withTitle:"识别",action:nil,keyEquivalent:"").submenu=recognitionMenu
        submenu("辅导",[("打开 InkTutor",#selector(tutor),"j")])
        NSApp.mainMenu=menu
        let conf=WKWebViewConfiguration()
        conf.websiteDataStore = .nonPersistent()
        conf.userContentController.addScriptMessageHandler(self,contentWorld:.page,name:"host")
        web=WKWebView(frame:.zero,configuration:conf)
        web.navigationDelegate=self
        let screen=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1320,height:860)
        window=WritingWindow(contentRect:NSRect(x:0,y:0,width:min(1420,screen.width-36),height:min(940,screen.height-64)),styleMask:[.titled,.resizable,.closable,.miniaturizable],backing:.buffered,defer:false)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.minSize=NSSize(width:960,height:640)
        window.title="InkTeX  ·  手写作业"
        window.isReleasedWhenClosed=false
        window.delegate=self
        window.contentView=web
        window.center()
        window.setFrameAutosaveName("InkTeX.Main")
        window.makeKeyAndOrderFront(nil)
        let ui=resources.appendingPathComponent("ui")
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(showBoard(_:)),
            name:.init("io.github.inksuite.showBoard"),object:nil)
        web.loadFileURL(ui.appendingPathComponent("index.html"),allowingReadAccessTo:ui)
        NSApp.activate(ignoringOtherApps:true)
    }
    @objc func changeXPreference(_ item:NSMenuItem) {
        let enabled=item.state != .on
        item.state=enabled ? .on : .off
        UserDefaults.standard.set(enabled,forKey:"preferLatinX")
        web.evaluateJavaScript(enabled ? "toast('已优先识别小写 x，下次识别生效')" : "toast('已恢复原始识别，下次识别生效')")
    }
    @objc func orderFrontStandardAboutPanel(_ sender:Any){NSApp.orderFrontStandardAboutPanel(sender)}
    @objc func command(_ sender:NSMenuItem){web.evaluateJavaScript("window.command('\(sender.keyEquivalent)')")}
    // Only the editor can attest that a stroke ended in its active scratch window.
    // Invalidate eligibility as soon as the user changes focus or hides the view.
    func windowDidResignKey(_ notification:Notification) {try? fm.removeItem(at:strokeURL)}
    func windowDidMiniaturize(_ notification:Notification) {try? fm.removeItem(at:strokeURL)}
    func applicationDidHide(_ notification:Notification) {try? fm.removeItem(at:strokeURL)}
    func applicationDidResignActive(_ notification:Notification) {try? fm.removeItem(at:strokeURL)}
    func applicationWillTerminate(_ notification:Notification) {
        try? fm.removeItem(at:visibleURL); try? fm.removeItem(at:strokeURL)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        decisionHandler(action.request.url?.isFileURL==true && action.request.url?.lastPathComponent=="index.html" ? .allow : .cancel)
    }
    func userContentController(_ controller:WKUserContentController,didReceive msg:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard msg.frameInfo.isMainFrame,let body=msg.body as? [String:Any],let op=body["op"] as? String else{replyHandler(nil,"无效请求");return}
        func ok(_ s:String=""){replyHandler(s,nil)}
        func fail(_ error:Error){replyHandler(nil,error.localizedDescription)}
        do{
            try fm.createDirectory(at:support,withIntermediateDirectories:true)
            if op=="tutor"{tutor();ok();return}
            if op=="viewGet"{
                let style=UserDefaults.standard.string(forKey:"workspaceStyle") ?? "paper"
                ok(startOnBoard ? (style.lowercased().contains("day") ? "day" : "board") : style)
                return
            }
            if op=="viewSet", let value=body["style"] as? String, ["board","paper","day","paperDay"].contains(value){
                UserDefaults.standard.set(value, forKey:"workspaceStyle");ok();return
            }
            if op=="penGet" {
                let size=UserDefaults.standard.double(forKey:"inkWidth")
                ok(String((0.6...8.0).contains(size) ? size : 1.9));return
            }
            if op=="penSet",let size=body["width"] as? Double,(0.6...8.0).contains(size) {
                UserDefaults.standard.set(size,forKey:"inkWidth");ok();return
            }
            if op=="fullscreen"{window.toggleFullScreen(nil);ok();return}
            if op=="scratchBusy" {try? fm.removeItem(at:strokeURL);ok();return}
            if op=="scratchVisible", let open=body["open"] as? Bool {
                try? fm.removeItem(at:strokeURL)
                if open {
                    try String(ProcessInfo.processInfo.processIdentifier).write(to:visibleURL,atomically:true,encoding:.utf8)
                } else { try? fm.removeItem(at:visibleURL) }
                ok();return
            }
            if op=="scratchGet" {
                ok(fm.fileExists(atPath:scratchURL.path) ? try String(contentsOf:scratchURL,encoding:.utf8) : "")
                return
            }
            if op=="scratchSet",let text=body["text"] as? String {
                try? fm.removeItem(at:strokeURL)
                let bytes=Data(text.utf8)
                try bytes.write(to:scratchURL,options:.atomic)
                if body["ink"] as? Bool == true, NSApp.isActive, window.isKeyWindow, window.isVisible,
                   !window.isMiniaturized, fm.fileExists(atPath:visibleURL.path) {
                    let hash=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
                    try hash.write(to:strokeURL,atomically:true,encoding:.utf8)
                }
                ok();return
            }
            if op=="restore" {ok(fm.fileExists(atPath:draft.path) ? try String(contentsOf:draft,encoding:.utf8):"");return}
            if op=="save",let str=body["text"] as? String{
                try Data(str.utf8).write(to:draft,options:.atomic);ok();return
            }
            if op=="copy",let s=body["text"] as? String{NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s,forType:.string);ok();return}
            if op=="load"{
                let panel=NSOpenPanel();panel.allowedContentTypes=[.json];panel.allowsMultipleSelection=false
                panel.beginSheetModal(for:window){result in
                    do{guard result == .OK,let url=panel.url else{ok();return}
                        guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<50000000 else{throw Issue("草稿过大")}
                        ok(try String(contentsOf:url,encoding:.utf8))
                    }catch{fail(error)}
                };return
            }
            if op=="recognize",let png=body["png"] as? String{
                let mixed=body["mixed"] as? Bool == true
                let prose=body["mode"] as? String=="text"
                let input=body["multi"] as? String ?? png
                let originalSymbols = !UserDefaults.standard.bool(forKey:"preferLatinX")
                queue.async {
                    do{
                        let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                        defer{try? fm.removeItem(at:dir)}
                        var payload=Data(input.utf8)
                        if mixed, var request=try JSONSerialization.jsonObject(with:payload) as? [String:Any] {
                            request["han"]=try hanSpans(png)
                            payload=try JSONSerialization.data(withJSONObject:request)
                        }
                        let text=try prose ? chinese(png) : (runPython("recognize",payload,dir,originalSymbols:originalSymbols)["text"] as? String ?? "")
                        DispatchQueue.main.async{ok(text)}
                    }catch{DispatchQueue.main.async{fail(error)}}
                };return
            }
            if op=="export",let ext=body["format"] as? String,["json","tex","pdf"].contains(ext),let payload=body["text"] as? String{
                let fileName=String((body["name"] as? String ?? "数学作业").prefix(90)).components(separatedBy:CharacterSet(charactersIn:"/:\\\n")).joined(separator:"-")
                let panel=NSSavePanel()
                panel.nameFieldStringValue=fileName+"."+ext
                panel.canCreateDirectories=true
                panel.allowedContentTypes=[UTType(filenameExtension:ext) ?? .data]
                panel.beginSheetModal(for:window){result in
                    guard result == .OK,let url=panel.url else{ok();return}
                    if ext=="pdf" {
                        let job=PrintComposer()
                        self.printJob=job
                        job.render(payload:Data(payload.utf8),ui:resources.appendingPathComponent("ui")) { output in
                            self.printJob=nil
                            do {
                                try output.get().write(to:url,options:.atomic)
                                ok(url.lastPathComponent)
                                NSWorkspace.shared.activateFileViewerSelecting([url])
                            } catch {fail(error)}
                        }
                        return
                    }
                    self.queue.async{
                        do{
                            let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                            defer{try? fm.removeItem(at:dir)}
                            let bytes=Data(payload.utf8)
                            if ext=="json"{try bytes.write(to:url,options:.atomic)}
                            else{
                                _=try runPython("export",bytes,dir)
                                let data=try Data(contentsOf:dir.appendingPathComponent("main."+ext))
                                try data.write(to:url,options:.atomic)
                            }
                            DispatchQueue.main.async{ok(url.lastPathComponent);NSWorkspace.shared.activateFileViewerSelecting([url])}
                        }catch{DispatchQueue.main.async{fail(error)}}
                    }
                };return
            }
            throw Issue("此操作不可用")
        }catch{fail(error)}
    }
}
let app=NSApplication.shared
let delegate=App()
app.setActivationPolicy(.regular)
app.delegate=delegate
app.run()
