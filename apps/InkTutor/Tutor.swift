import AppKit
import WebKit
struct Item: Codable { let title:String;let body:String;var request_id:String? }
struct Feed: Codable { let items:[Item] }
class Card: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with e:NSEvent) { window?.performDrag(with:e) }
}
class Label: NSTextField {
    override func hitTest(_ p:NSPoint)->NSView? { nil }
}
class Question: NSTextView {
    var onSend:(()->Void)?
    var onEsc:(()->Void)?
    override func keyDown(with e:NSEvent){
        if hasMarkedText(){super.keyDown(with:e);return}
        if (e.keyCode==36 || e.keyCode==76) && !e.modifierFlags.contains(.shift){ onSend?();return }
        if e.keyCode==53 { onEsc?();return }
        super.keyDown(with:e)
    }
    override func performKeyEquivalent(with e:NSEvent)->Bool{
        if e.modifierFlags.intersection(.deviceIndependentFlagsMask)==[.command] {
            switch e.charactersIgnoringModifiers {
            case "a":selectAll(nil)
            case "c":copy(nil)
            case "v":pasteAsPlainText(nil)
            case "x":cut(nil)
            case "z":undoManager?.undo()
            default:return super.performKeyEquivalent(with:e)
            }
            return true
        }
        return super.performKeyEquivalent(with:e)
    }
}
class TutorPanel: NSPanel {
    override var canBecomeKey:Bool { true }
    override var canBecomeMain:Bool { false }
}
let green=NSColor(srgbRed:0.52,green:0.94,blue:0.78,alpha:1)
let faint=NSColor(srgbRed:0.72,green:0.83,blue:0.81,alpha:1)
class Tutor: NSObject,NSApplicationDelegate,WKNavigationDelegate,WKScriptMessageHandler {
    let base=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/InkSuite/Tutor")
    var ai=NSButton(), autoButton=NSButton(), busy=false
    var gate=AutoGate(), autoInFlight=false, manualReceipt=false
    var progress="",lastSent=""
    var feedback="", feedbackUntil=Date.distantPast
    @objc func configure() {
        guard !busy && captures==0 else { return }
        gate.stop()
        let defaults=UserDefaults.standard
        TutorSettings().show(first:!defaults.bool(forKey:"hasSeenSetup"))
        defaults.set(true,forKey:"hasSeenSetup")
        lookError=""; err=""; lastFrame=nil;feedback=""
        render()
    }
    func request(text:String="",png:Data?=nil,automatic:Bool=false) {
        let mode=TutorMode.selected
        guard mode != .local, !busy else {return}
        autoInFlight=automatic;manualReceipt=false
        busy=true;lookError="";err="";feedback="";render()
        DispatchQueue.global(qos:.userInitiated).async {
            let reply=TutorRequest.run(mode:mode,text:text,png:png,automatic:automatic)
            DispatchQueue.main.async {
                self.busy=false;self.autoInFlight=false
                if automatic {self.lastFrame=nil}
                if automatic && self.gate.remaining==0 {self.temporary("已达本次上限，自动辅导已停止")}
                switch reply {
                case .failed(let message):
                    self.gate.stop()
                    self.lookError=message
                case .quiet:
                    if self.manualReceipt {self.temporary("看过了，继续。")}
                case .posted:
                    if !text.isEmpty && self.edit.string.trimmingCharacters(in:.whitespacesAndNewlines)==text {
                        self.edit.string=""
                        if self.asking {self.toggleAsk()}
                    }
                    self.collapsed=false
                    self.refresh()
                }
                self.render()
            }
        }
    }
    let web=WKWebView(frame:NSRect(x:16,y:50,width:352,height:150))
    let edit=Question(frame:NSRect(x:0,y:0,width:343,height:65))
    let scroll=NSScrollView(),status=Label(labelWithString:"")
    var ask=NSButton(),send=NSButton(),ready=false,asking=false,displayed="",size:CGFloat=120
    var look=NSButton(),captures=0,lookError="",pending=0,connected=false
    var lastFrame:InkReview.Frame?, lastTap=Date.distantPast
    var mergedUntil=Date.distantPast
    let receipt=Label(labelWithString:"")
    var notice: String {
        if !lookError.isEmpty { return lookError }
        if busy { return autoInFlight ? (manualReceipt ? "已合并查看，等待回复…" : "正在检查新笔迹…") : "已发送，等待回复…" }
        if feedbackUntil>Date() && !feedback.isEmpty {return feedback}
        if captures>0 { return "正在读取这一屏笔迹…" }
        if mergedUntil>Date() { return "已合并连续点按，沿用上一次查看" }
        if gate.enabled {return progress}
        if TutorMode.selected == .local && pending>0 {
            return connected ? "已提交 \(pending) 次草稿查看，等待点评" : "草稿已暂存 \(pending) 次，等待本地辅导程序"
        }
        return ""
    }
    var err=""
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){ready=true;render()}
    func userContentController(_ u:WKUserContentController,didReceive m:WKScriptMessage){
        if m.name=="height",let n=m.body as? NSNumber {
            size=max(28,min(390,ceil(n.doubleValue)+4));render()
        }
    }
    func statusLine(){
        let stamp=(try? base.appendingPathComponent("pulse").resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate
        let on=(stamp?.timeIntervalSinceNow ?? -999) > -110
        let direct=TutorMode.selected != .local
        connected=on || direct
        pending=((try? FileManager.default.contentsOfDirectory(atPath:base.appendingPathComponent("reviews").path)) ?? []).filter{$0.hasPrefix("look-") && $0.hasSuffix(".png")}.count
        let n=((try? FileManager.default.contentsOfDirectory(atPath:base.appendingPathComponent("questions").path)) ?? []).filter{$0.hasSuffix(".txt")}.count
        let state=direct ? (TutorMode.selected == .api ? "API" : "订阅") : on ? (n>0 ? "待回复" : "辅导中") : (n>0 ? "已暂存" : "未连接")
        count.stringValue=state+"  ·  "+String(index+1)+" / "+String(items.count)
        receipt.stringValue=notice
        receipt.textColor=lookError.isEmpty && connected ? green : NSColor(srgbRed:1,green:0.82,blue:0.57,alpha:1)
        autoButton.title=gate.enabled ? "停止 · \(gate.remaining)" : "自动"
        autoButton.contentTintColor=gate.enabled ? .systemOrange : green
        autoButton.isEnabled=gate.enabled || (!busy && captures==0)
        look.title=busy && !autoInFlight ? "等待中" : "看一眼"
        ai.isEnabled = !busy && captures==0
        look.isEnabled = !busy || (autoInFlight && -lastTap.timeIntervalSinceNow < InkReview.doubleTap)
        send.isEnabled = !busy && captures==0
        edit.isEditable = !busy
        status.stringValue=err.isEmpty ? (direct ? "仅发送文字    ⇧回车换行    Esc 收起" : on ? "回车发送    ⇧回车换行    Esc 收起" : "本轮未连接，问题将暂存在本机") : err
    }
    @objc func lookNow(){
        if busy {
            if autoInFlight && -lastTap.timeIntervalSinceNow<InkReview.doubleTap,
               let frame=try? readFrame(), frame.png==lastFrame?.png {
                manualReceipt=true;render()
            }
            return
        }
        feedback=""
        let pressed=Date()
        captures+=1;lookError="";mergedUntil = .distantPast
        statusLine();render()
        // InkTeX debounces pan/zoom saves for 220 ms. Freeze once, before waiting for a reply.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.26) { [weak self] in
            guard let self=self else {return}
            defer {self.captures-=1;self.statusLine();self.render()}
            do {
                let frame=try self.readFrame()
                self.lastSent=frame.source
                self.gate.manual(frame.source,now:self.uptime)
                if frame.matches(self.lastFrame,after:pressed.timeIntervalSince(self.lastTap)) {
                    self.mergedUntil=Date().addingTimeInterval(2)
                    return
                }
                if TutorMode.selected == .local {
                    try InkReview.save(frame,base:self.base,pressed:pressed)
                } else if !self.busy {
                    self.request(png:frame.png)
                } else {return}
                self.lastFrame=frame;self.lastTap=pressed
                DispatchQueue.main.asyncAfter(deadline:.now()+0.7) { [weak self] in
                    if self?.lastTap == pressed {self?.lastFrame=nil}
                }
            } catch let error as InkReview.Failure {self.lookError=error.rawValue}
              catch {self.lookError="没能保存这一屏，请重试"}
        }
    }
    @objc func submit(){
        guard !busy && captures==0 else {return}
        let txt=edit.string.trimmingCharacters(in:.whitespacesAndNewlines)
        if txt.isEmpty { return }
        if txt.count>3500 {err="请将问题缩短至 3500 字以内";statusLine();return}
        if TutorMode.selected != .local {request(text:txt);return}
        do {
            let dir=base.appendingPathComponent("questions")
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let name=String(Int(Date().timeIntervalSince1970*1000))+"-"+String(UUID().uuidString.prefix(6))+".txt"
            try txt.write(to:dir.appendingPathComponent(name),atomically:true,encoding:.utf8)
            edit.string="";err="";toggleAsk()
        }catch{err="暂存失败，问题仍保留在输入框中";statusLine()}
    }
    @objc func toggleAsk(){
        asking.toggle();render()
        if asking {panel.makeKey();panel.makeFirstResponder(edit)}
        else { panel.makeFirstResponder(nil);panel.resignKey() }
    }
    let panel=TutorPanel(contentRect:NSRect(x:0,y:0,width:366,height:210),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let card=Card()
    let title=Label(labelWithString:""),body=Label(wrappingLabelWithString:""),count=Label(labelWithString:"")
    var fold=NSButton(),left=NSButton(),right=NSButton(),closeBtn=NSButton()
    var data=Data(), items=[Item](),index=0,collapsed=false
    lazy var file=base.appendingPathComponent("notes.json")
    func button(_ text:String,_ hint:String,_ sel:Selector)-> NSButton{
        let b=NSButton(title:text,target:self,action:sel)
        b.isBordered=false;b.font = .systemFont(ofSize:18,weight:.medium)
        b.contentTintColor=faint;b.toolTip=hint;b.setAccessibilityLabel(hint)
        card.addSubview(b);return b
    }
    func applicationDidFinishLaunching(_ n:Notification){
        try? FileManager.default.createDirectory(at:base,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        panel.title="InkTutor · 解题提示"
        let menu = NSMenu()
        let editMenu = NSMenu(title:"编辑")
        menu.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu=editMenu
        for (caption,action,key) in [("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            editMenu.addItem(withTitle:caption,action:Selector(action),keyEquivalent:key)
        }
        NSApp.mainMenu=menu
        panel.level = .floating; panel.isFloatingPanel=true;panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=true
        panel.hidesOnDeactivate=false;panel.isMovableByWindowBackground=true;panel.isReleasedWhenClosed=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.becomesKeyOnlyIfNeeded=true;panel.contentView=card;card.wantsLayer=true
        card.layer?.backgroundColor=NSColor(srgbRed:0.048,green:0.148,blue:0.144,alpha:0.985).cgColor
        card.layer?.borderWidth=1;card.layer?.cornerRadius=16;card.layer?.borderColor=green.withAlphaComponent(0.5).cgColor
        title.textColor=green;title.font = .systemFont(ofSize:14,weight:.semibold)
        body.textColor = .white;body.font = .systemFont(ofSize:16)
        count.textColor=faint;count.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        receipt.font = .systemFont(ofSize:12.5,weight:.medium)
        for l in [title,count,status,receipt] {card.addSubview(l)}
        web.configuration.userContentController.add(self,name:"height")
        web.navigationDelegate=self
        card.addSubview(web)
        let url=Bundle.main.url(forResource:"card",withExtension:"html")!
        web.loadFileURL(url,allowingReadAccessTo:url.deletingLastPathComponent())
        autoButton=button("自动","开启或停止停笔自动辅导，设置接入方式后可用",#selector(toggleAutomatic))
        autoButton.font = .systemFont(ofSize:12.5,weight:.semibold)
        ai=button("AI","设置订阅或 API Key",#selector(configure))
        ai.font = .systemFont(ofSize:13,weight:.bold);ai.contentTintColor=green
        ask=button("提问 ＋","展开或收起提问",#selector(toggleAsk))
        look=button("看一眼","查看 InkTeX 草稿本已保存的这一屏笔迹。半秒内重复点按合并。联网时发送给所选服务。",#selector(lookNow))
        look.font = .systemFont(ofSize:13.5,weight:.semibold)
        look.contentTintColor=NSColor(srgbRed:0.035,green:0.2,blue:0.17,alpha:1)
        look.wantsLayer=true;look.layer?.backgroundColor=green.cgColor;look.layer?.cornerRadius=8
        look.setAccessibilityLabel("看一眼")
        send=button("发送 ↵","发送问题",#selector(submit))
        for b in [ask,send]{b.font = .systemFont(ofSize:14,weight:.semibold);b.contentTintColor=green}
        edit.isRichText=false;edit.allowsUndo=true;edit.font = .systemFont(ofSize:15)
        edit.textColor = .white;edit.insertionPointColor=green;edit.textContainerInset=NSSize(width:7,height:6)
        edit.backgroundColor=NSColor(srgbRed:0.1,green:0.23,blue:0.22,alpha:1)
        edit.isVerticallyResizable=true;edit.isHorizontallyResizable=false
        edit.autoresizingMask=[.width];edit.textContainer?.widthTracksTextView=true
        edit.isAutomaticQuoteSubstitutionEnabled=false;edit.isAutomaticDashSubstitutionEnabled=false
        edit.onSend={[weak self] in self?.submit()};edit.onEsc={[weak self] in self?.toggleAsk()}
        scroll.hasVerticalScroller=true;scroll.autohidesScrollers=true;scroll.documentView=edit;scroll.drawsBackground=false
        scroll.wantsLayer=true;scroll.layer?.cornerRadius=9;scroll.layer?.masksToBounds=true
        status.font = .systemFont(ofSize:12);status.textColor=faint
        card.addSubview(scroll)
        scroll.isHidden=true;status.isHidden=true;send.isHidden=true
        fold=button("−","收起或展开",#selector(toggle));closeBtn=button("×","关闭提示窗",#selector(quit))
        left=button("‹","上一条",#selector(back));right=button("›","下一条",#selector(next))
        let v=(NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x:v.maxX-403,y:v.maxY-55))
        refresh()
        panel.orderFrontRegardless()
        Timer.scheduledTimer(withTimeInterval:0.55,repeats:true){[weak self] _ in
            self?.pollAutomatic();self?.refresh()
        }
        if !UserDefaults.standard.bool(forKey:"hasSeenSetup") {
            DispatchQueue.main.async { [weak self] in self?.configure() }
        }
    }
    func refresh() {
        let previous=receipt.stringValue
        statusLine()
        if let d=try? Data(contentsOf:file), d != data, let f=try? JSONDecoder().decode(Feed.self,from:d), !f.items.isEmpty {
            if !data.isEmpty, f.items.last?.request_id != nil {collapsed=false;lookError=""}
            data=d;items=f.items;index=items.count-1
            render()
        } else if items.isEmpty {
            items=[Item(title:"草稿点评",body:"在草稿本写一段，点「看一眼」检查推导。需要停笔提示时点「自动」。可随时点 AI 切换接入方式。")]
            render()
        } else if previous != notice { render() }
    }
    func render(){
        guard !items.isEmpty else{return}
        let msg=items[index],w:CGFloat=384
        if ready && msg.body != displayed {
            displayed=msg.body
            web.callAsyncJavaScript("paint(text)",arguments:["text":msg.body],in:nil,in:.page,completionHandler:nil)
        }
        let extra:CGFloat=asking ? 115 : 0
        let bar:CGFloat=notice.isEmpty ? 0 : 24
        let h:CGFloat=(collapsed ? 45 : size+87+extra)+bar
        let orig=panel.frame,vis=(panel.screen ?? NSScreen.screens[0]).visibleFrame
        panel.setFrame(NSRect(x:min(max(orig.minX,vis.minX),vis.maxX-w),y:max(vis.minY,min(orig.maxY,vis.maxY)-h),width:w,height:h),display:true)
        title.stringValue=msg.title;title.frame=NSRect(x:16,y:h-34,width:w-(collapsed ? 237 : 199),height:22)
        title.lineBreakMode = .byTruncatingTail
        autoButton.frame=NSRect(x:collapsed ? w-216 : w-179,y:h-36,width:70,height:28)
        ai.isHidden=collapsed;ai.frame=NSRect(x:w-106,y:h-36,width:35,height:28)
        closeBtn.frame=NSRect(x:w-36,y:h-36,width:28,height:28)
        fold.title=collapsed ? "+" : "−";fold.frame=NSRect(x:w-66,y:h-36,width:28,height:28)
        web.frame=NSRect(x:16,y:42+extra+bar,width:w-32,height:size)
        receipt.frame=NSRect(x:17,y:collapsed ? 7 : 43+extra,width:w-32,height:19)
        receipt.isHidden=bar==0
        count.frame=NSRect(x:17,y:11+extra,width:120,height:18)
        look.frame=NSRect(x:collapsed ? w-143 : 139,y:collapsed ? h-36 : 7+extra,width:71,height:27)
        ask.frame=NSRect(x:213,y:7+extra,width:90,height:27);ask.title=asking ? "收起提问 −" : "提问 ＋"
        left.frame=NSRect(x:w-80,y:6+extra,width:30,height:28);right.frame=NSRect(x:w-44,y:6+extra,width:30,height:28)
        left.isEnabled=index>0;right.isEnabled=index+1<items.count
        for view in [web,count,left,right,ask] as [NSView] { view.isHidden=collapsed }
        scroll.frame=NSRect(x:16,y:42,width:w-32,height:69)
        send.frame=NSRect(x:w-85,y:8,width:70,height:29)
        status.frame=NSRect(x:18,y:12,width:275,height:18)
        for v in [scroll,status,send] as [NSView] {v.isHidden=collapsed || !asking}
        statusLine()
        panel.invalidateShadow()
    }
    @objc func toggle(){ if asking{toggleAsk()};collapsed.toggle();render() }
    @objc func quit(){ NSApp.terminate(nil) }
    @objc func back(){index=max(0,index-1);render()}
    @objc func next(){index=min(items.count-1,index+1);render()}
}
@main
enum InkTutorMain {
    static func main() {
        let a=NSApplication.shared
        let delegate=Tutor()
        a.setActivationPolicy(.accessory)
        a.delegate=delegate
        withExtendedLifetime(delegate) { a.run() }
    }
}
