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
    let bridge=LocalBridge()
    var route=RouteGuard(keys:Installation.registration?.keys ?? [])
    var drafts=[RouteTarget:String](),routeButton=NSButton(),painted=false
    var initialInk=Set<InkReview.Draft.Stroke>()
    var ai=NSButton(), autoButton=NSButton(), busy=false
    var gate=AutoGate(), autoInFlight=false, manualReceipt=false
    var progress="",lastSent=""
    var feedback="", feedbackUntil=Date.distantPast
    var activity:Activity!
    var book:Notebook!
    var watched="",inkHint="",session="",pendingRevision=""
    var stableSince=0.0
    var queued:Manual?, sendingText=false, captureGeneration=0
    var studyButton=NSButton(),accept=NSButton(),dismiss=NSButton()
    var canVote=false,showingHistory=false,localTextPending=false
    var confirmedProvider:TutorMode?
    var idle:Bool {!busy && captures==0 && queued==nil}
    var backupButton=NSButton(), backupAvailable=false
    @objc func configure() { openSettings(offerBackup:false) }
    @objc func chooseBackup() {
        guard backupAvailable, TutorMode.selected.offersGoogleBackup else {return}
        openSettings(offerBackup:true)
    }
    private func openSettings(offerBackup:Bool) {
        guard idle,routeOK,route.target == .standard else {return}
        gate.stop()
        let defaults=UserDefaults.standard
        confirmedProvider=nil
        backupAvailable=false
        TutorSettings().show(first:!defaults.bool(forKey:"hasSeenSetup"),offerBackup:offerBackup)
        defaults.set(true,forKey:"hasSeenSetup")
        if book?.active != nil {book.active=nil;showingHistory=true;temporary("已解除附题，可在辅导设置中重新选择")}
        lookError=""; err=""; lastFrame=nil;canVote=false
        render()
    }
    @objc func study(){
        guard idle else {return}
        guard routeOK,let activity,let book else {return}
        let ticket=route.epoch
        let prior=book.current
        let wasOn=gate.enabled
        if wasOn {stopAutomatic("")}
        let dialog=StudyDialog(book:book)
        dialog.allowSave={[weak self] in
            guard let self else {throw LocalBridge.Problem.changed}
            return try self.bridge.authorize(self.route,at:ticket)
        }
        if let mode=dialog.show(selected:activity.policy.mode,stats:activity.report,online:online && TutorMode.selected != .desktop,localChat:localProfile != nil), ticket==route.epoch,routeOK {
            let changed=prior?.id != book.active
            activity.select(mode,changedLesson:changed)
            if changed {canVote=false;showingHistory=true}
            lookError=activity.blocked ? "统计无法保存，自动辅导已停用":""
            lastFrame=nil
        }
        if wasOn {temporary("已停止自动辅导，需要时请重新开启")}
        render()
    }
    @objc func vote(_ sender:NSButton){
        guard canVote, index==items.count-1, !showingHistory,routeOK,let activity else {return}
        activity.vote(accepted:sender===accept)
        canVote=false
        temporary(activity.blocked ? "统计无法保存" : "已记入本机统计")
        render()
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
        if queued != nil {return "手动请求已排队，当前回复后优先发送"}
        if busy && TutorMode.selected == .desktop {return "正在交给 Gemini Mac…"}
        if busy && TutorMode.selected == .agy {return "Google 直连 · 正在等待 Antigravity 回复…"}
        if busy && TutorMode.selected.paired {return "等待助手接收并回复，请保持 ink_next 活跃"}
        if busy { return autoInFlight ? (manualReceipt ? "已合并查看，等待回复…" : "正在检查新笔迹…") : "已发送，等待回复…" }
        if feedbackUntil>Date() && !feedback.isEmpty {return feedback}
        if online && TutorMode.selected.paired && !TutorMode.selected.hasPairing(TutorMode.pairing) {
            return "助手已断开，请在 AI 中重新配对"
        }
        if online && TutorMode.selected == .desktop {return "在 Gemini Mac 确认发送，回复留在 Gemini"}
        if captures>0 { return "正在读取这一屏笔迹…" }
        if mergedUntil>Date() { return "已合并连续点按，沿用上一次查看" }
        if gate.enabled {return progress}
        if localProfile != nil && generation==nil {return "仅暂存到所选对话。在原对话说「开始辅导」接入"}
        if !online && pending>0 {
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
        routeButton.title=(localProfile?.title ?? (route.target == .standard ? "通用":"选对话"))+(route.binding == .idle ? " ▾":"")
        routeButton.isEnabled=idle && route.binding == .idle
        routeButton.toolTip=generation != nil ? "已由当前对话接管，请先回原对话停止辅导":"选择暂存目标，或切换到通用辅导"
        guard route.target != nil,let activity,let book else {
            for b in [ai,autoButton,look,send,ask,studyButton,accept,dismiss] {b.isEnabled=false}
            backupButton.isHidden=true
            count.stringValue=route.binding == .unavailable ? "请核对连接":"等待接入"
            receipt.stringValue="";status.stringValue=""
            studyButton.title="辅导设置";autoButton.title="自动"
            return
        }
        let stamp=(try? base.appendingPathComponent("pulse").resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate
        let on=(stamp?.timeIntervalSinceNow ?? -999) > -110
        let direct=online
        connected=on || direct
        pending=((try? FileManager.default.contentsOfDirectory(atPath:base.appendingPathComponent("reviews").path)) ?? []).filter{$0.hasPrefix("look-") && $0.hasSuffix(".png")}.count
        let n=((try? FileManager.default.contentsOfDirectory(atPath:base.appendingPathComponent("questions").path)) ?? []).filter{$0.hasSuffix(".txt")}.count
        localTextPending=n>0
        let desktop=direct && TutorMode.selected == .desktop
        let state=direct ? TutorMode.selected.shortName : on ? (n>0 ? "待回复" : "辅导中") : (n>0 ? "已暂存" : "未连接")
        let fraction=String(index+1)+"/"+String(items.count)
        count.stringValue=state.count>7 ? state : state+" · "+fraction
        count.toolTip=state+" · "+fraction
        receipt.stringValue=notice
        receipt.toolTip=notice
        receipt.textColor=lookError.isEmpty && connected ? green : NSColor(srgbRed:1,green:0.82,blue:0.57,alpha:1)
        autoButton.title=gate.enabled ? "停止 · \(activity.remaining)" : "自动"
        autoButton.contentTintColor=gate.enabled ? .systemOrange : green
        autoButton.isEnabled=gate.enabled || (!desktop && idle && (localProfile==nil || (generation != nil && bridge.snapshot().1)))
        ai.isEnabled=idle && route.target == .standard
        autoButton.toolTip=desktop ? "Gemini Mac 只支持手动交接" : localProfile != nil ? "由原对话启动。此处只暂停或恢复自动看图，不结束对话。":"开启或停止停笔自动辅导"
        studyButton.isEnabled=idle
        let current=book.current
        studyButton.title=current.map {"已附题 · "+String($0.title.prefix(13))} ?? "辅导设置 · 题目与用量"
        studyButton.toolTip=current.map {"联网附带「\($0.title)」、偏好及最近摘要。点击更改。"} ?? "自动模式、题库、教学偏好和用量"
        if localProfile != nil {studyButton.toolTip="仅供所选对话使用的题库、教学偏好和本机统计"}
        accept.isEnabled=canVote && index==items.count-1 && !showingHistory && !busy
        dismiss.isEnabled=accept.isEnabled
        // Opening the editor only requires a destination. Sending has separate guards.
        ask.isEnabled=true
        look.isEnabled=queued==nil && captures==0 && !(desktop && busy)
        send.isEnabled=look.isEnabled && !sendingText
        edit.isEditable = !sendingText && (queued==nil || queued?.frame != nil)
        let sending=desktop ? "交给 Gemini Mac" : current==nil ? "仅发文字":"文字及本题摘要"
        status.stringValue=err.isEmpty ? (direct ? sending+"    ⇧回车换行    Esc 收起" : on ? "回车发送    ⇧回车换行    Esc 收起" : "本轮未连接，问题将暂存在本机") : err
    }
    @objc func submit(){
        guard routeOK,queued==nil && captures==0 && !sendingText else {refresh();return}
        let txt=edit.string.trimmingCharacters(in:.whitespacesAndNewlines)
        if txt.isEmpty { return }
        if txt.count>3500 {err="请将问题缩短至 3500 字以内";statusLine();return}
        if online {
            enqueue(Manual(text:txt,frame:nil,session:nil))
            return
        }
        do {
            try bridge.write(route,at:route.epoch) { dest in
                try LocalBridge.post(txt,lesson:localProfile != nil ? book.current:nil,to:dest)
                if localProfile != nil {
                    if let g=generation {LocalBridge.withdraw(dest,generation:g)}
                    _=activity.reserve(automatic:false)
                }
            }
            edit.string="";err="";toggleAsk()
        }catch{err="暂存失败，问题仍保留在输入框中";statusLine()}
    }
    @objc func toggleAsk(){
        guard routeOK else {refresh();return}
        asking.toggle();render()
        if asking {panel.makeKey();panel.makeFirstResponder(edit)}
        else { panel.makeFirstResponder(nil);panel.resignKey() }
    }
    let panel=TutorPanel(contentRect:NSRect(x:0,y:0,width:366,height:210),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let card=Card()
    let title=Label(labelWithString:""),body=Label(wrappingLabelWithString:""),count=Label(labelWithString:"")
    var fold=NSButton(),left=NSButton(),right=NSButton(),closeBtn=NSButton()
    var data=Data(), items=[Item](),index=0,collapsed=false
    var file:URL {base.appendingPathComponent("notes.json")}
    func button(_ text:String,_ hint:String,_ sel:Selector)-> NSButton{
        let b=NSButton(title:text,target:self,action:sel)
        b.isBordered=false;b.font = .systemFont(ofSize:18,weight:.medium)
        b.contentTintColor=faint;b.toolTip=hint;b.setAccessibilityLabel(hint)
        card.addSubview(b);return b
    }
    func applicationDidFinishLaunching(_ n:Notification){
        try? FileManager.default.createDirectory(at:Installation.standard.appendingPathComponent("Tutor"),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        GeminiHandoff.clean(before:Date().addingTimeInterval(-180))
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
        setupControls()
        let v=(NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x:v.maxX-403,y:v.maxY-55))
        refresh()
        panel.orderFrontRegardless()
        Timer.scheduledTimer(withTimeInterval:0.55,repeats:true){[weak self] _ in
            self?.refresh();self?.pollAutomatic()
        }
        if !bridge.enabled && !UserDefaults.standard.bool(forKey:"hasSeenSetup") {
            DispatchQueue.main.async { [weak self] in self?.configure() }
        }
    }
    func setupControls() {
        routeButton=button("选对话","选择本机对话或通用辅导",#selector(selectRoute))
        routeButton.font = .systemFont(ofSize:12.5,weight:.semibold)
        routeButton.contentTintColor=green
        autoButton=button("自动","开启或停止停笔自动辅导，设置接入方式后可用",#selector(toggleAutomatic))
        autoButton.font = .systemFont(ofSize:12.5,weight:.semibold)
        backupButton=button("换用 Google 直连…","选择 Antigravity 作为备用，不会重发上次内容",#selector(chooseBackup))
        backupButton.font = .systemFont(ofSize:12.5,weight:.semibold)
        backupButton.contentTintColor=green
        backupButton.alignment = .left
        backupButton.isHidden=true
        ai=button("AI","选择模型服务、桌面应用或本机助手",#selector(configure))
        ai.font = .systemFont(ofSize:13,weight:.bold);ai.contentTintColor=green
        studyButton=button("辅导设置","更改题目、教学偏好和自动模式",#selector(study))
        accept=button("采纳","对此条点评标记采纳，仅本机统计",#selector(vote(_:)))
        dismiss=button("忽略","对此条点评标记忽略，仅本机统计",#selector(vote(_:)))
        for b in [studyButton,accept,dismiss]{b.font = .systemFont(ofSize:12.5,weight:.medium)}
        studyButton.alignment = .left
        studyButton.contentTintColor=green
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
    }
    func refresh() {
        syncRoute()
        let previous=receipt.stringValue
        statusLine()
        if route.target==nil {
            let paused=route.binding == .unavailable
            let heading=paused ? "接入暂停":"选择对话"
            if items.first?.title != heading {
                items=[Item(title:heading,body:paused ? "接入配置或在线标记不一致，已暂停收发。请在原对话核对状态。" : "在原对话说「开始辅导」即可接入。点「选对话」可先在本机暂存，或选择通用辅导。")]
                index=0;render()
            }
            return
        }
        defer {consumeReplies()}
        if let d=try? Data(contentsOf:file), d != data, let f=try? JSONDecoder().decode(Feed.self,from:d), !f.items.isEmpty {
            if !data.isEmpty, f.items.last?.request_id != nil {collapsed=false;lookError=""}
            data=d;items=f.items;index=items.count-1;canVote=false;showingHistory=false
            render()
        } else if items.isEmpty {
            items=[Item(title:"草稿点评",body:localProfile != nil ? "在原对话开始辅导，或先在本机暂存问题。点「看一眼」发送当前画布，文字提问不会带图。" : "在草稿本写一段，点「看一眼」检查推导。点「辅导设置」选择题目、教学偏好和自动模式。需要停笔提示时点「自动」。")]
            render()
        } else if previous != notice { render() }
    }
    func render(){
        guard !items.isEmpty else{return}
        let msg=items[index],w:CGFloat=384
        if ready && msg.body != displayed {
            displayed=msg.body
            let epoch=route.epoch
            web.callAsyncJavaScript("paint(text)",arguments:["text":msg.body],in:nil,in:.page){ [weak self] _ in
                guard let self,self.route.epoch==epoch,self.displayed==msg.body else {return}
                self.painted=true;self.web.isHidden=self.collapsed
            }
        }
        let extra:CGFloat=asking ? 115 : 0
        let backup=backupAvailable && !lookError.isEmpty && idle && route.target == .standard && TutorMode.selected.offersGoogleBackup
        let bar:CGFloat=notice.isEmpty ? 0 : (backup ? 49:24)
        let h:CGFloat=(collapsed ? 45 : size+119+extra)+bar
        let orig=panel.frame,vis=(panel.screen ?? NSScreen.screens[0]).visibleFrame
        panel.setFrame(NSRect(x:min(max(orig.minX,vis.minX),vis.maxX-w),y:max(vis.minY,min(orig.maxY,vis.maxY)-h),width:w,height:h),display:true)
        title.toolTip=msg.title
        title.stringValue=(showingHistory ? "历史 · " : "")+msg.title
        if collapsed,let lesson=book?.current {title.stringValue="已附题 · "+lesson.title}
        if collapsed,let profile=localProfile {title.stringValue=profile.title+(book?.current==nil ? "":" · 已附题")}
        title.frame=NSRect(x:16,y:h-34,width:w-(collapsed ? 237 : 199),height:22)
        title.lineBreakMode = .byTruncatingTail
        routeButton.isHidden=collapsed || !bridge.enabled
        routeButton.frame=NSRect(x:12,y:h-36,width:92,height:28)
        if !routeButton.isHidden {title.frame=NSRect(x:110,y:h-34,width:93,height:22)}
        autoButton.frame=NSRect(x:collapsed ? w-216 : w-179,y:h-36,width:70,height:28)
        ai.isHidden=collapsed;ai.frame=NSRect(x:w-106,y:h-36,width:35,height:28)
        closeBtn.frame=NSRect(x:w-36,y:h-36,width:28,height:28)
        fold.title=collapsed ? "+" : "−";fold.frame=NSRect(x:w-66,y:h-36,width:28,height:28)
        web.frame=NSRect(x:16,y:74+extra+bar,width:w-32,height:size)
        studyButton.frame=NSRect(x:16,y:41+extra+bar,width:233,height:27)
        accept.frame=NSRect(x:254,y:41+extra+bar,width:52,height:27)
        dismiss.frame=NSRect(x:315,y:41+extra+bar,width:52,height:27)
        let receiptY:CGFloat=collapsed ? 7 : 43+extra
        backupButton.isHidden = !backup
        backupButton.frame=NSRect(x:16,y:receiptY-3,width:w-32,height:23)
        receipt.frame=NSRect(x:17,y:receiptY+(backup ? 24:0),width:w-32,height:19)
        receipt.isHidden=bar==0
        count.frame=NSRect(x:17,y:11+extra,width:120,height:18)
        look.frame=NSRect(x:collapsed ? w-143 : 139,y:collapsed ? h-36 : 7+extra,width:71,height:27)
        ask.frame=NSRect(x:213,y:7+extra,width:90,height:27);ask.title=asking ? "收起提问 −" : "提问 ＋"
        left.frame=NSRect(x:w-80,y:6+extra,width:30,height:28);right.frame=NSRect(x:w-44,y:6+extra,width:30,height:28)
        left.isEnabled=index>0;right.isEnabled=index+1<items.count
        for view in [web,count,left,right,ask,studyButton,accept,dismiss] as [NSView] { view.isHidden=collapsed }
        web.isHidden=collapsed || !painted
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
#if !INK_PANEL_TEST
@main
enum InkTutorMain {
    static func main() {
        let a=NSApplication.shared
        Installation.start()
        let delegate=Tutor()
        a.setActivationPolicy(.accessory)
        a.delegate=delegate
        withExtendedLifetime(delegate) { a.run() }
    }
}
#endif
