import AppKit

extension Tutor {
    var localProfile:LocalRegistration.Profile? {bridge.profile(route.target)}
    var base:URL {bridge.folder(route.target)}
    var online:Bool {route.target == .standard && TutorMode.selected != .local}
    var generation:String? {
        if case let .bound(_,g)=route.binding {return g}
        return nil
    }
    var routeOK:Bool {
        guard let target=route.target else {return false}
        return route.permits(target,at:route.epoch,observing:bridge.snapshot().0)
    }
    func syncRoute() {
        let (binding,enable)=bridge.snapshot()
        let old=route
        guard route.sync(binding) else {return}
        if !bridge.enabled && binding == .idle {_=route.choose(.standard)}
        resetRoute(old)
        if generation != nil && enable {beginLocalAutomatic()}
    }
    func resetRoute(_ old:RouteGuard) {
        if let prior=old.target {
            drafts[prior]=edit.string
            if case let .bound(_,g)=old.binding {
                LocalBridge.withdraw(bridge.folder(prior),generation:g)
            }
        }
        confirmedProvider=nil;backupAvailable=false
        gate.stop();cancelPendingImage();queued=nil
        watched="";session="";stableSince=0;pendingRevision="";progress="";lastSent=""
        initialInk=[];lastFrame=nil;lastTap = .distantPast;mergedUntil = .distantPast
        panel.makeFirstResponder(nil);edit.unmarkText()
        edit.string=route.target.flatMap{drafts[$0]} ?? "";edit.undoManager?.removeAllActions()
        asking=false;pending=0;err="";lookError="";feedback="";connected=false
        data=Data();items=[];index=0;displayed="";canVote=false;showingHistory=false;collapsed=false
        web.isHidden=true;painted=false;title.stringValue="";receipt.stringValue=""
        if route.target != nil {
            book=Notebook(folder:base)
            activity=Activity(folder:base)
        } else {
            book=nil;activity=nil
        }
        panel.title="InkTutor · "+(localProfile?.title ?? (route.target == .standard ? "通用辅导":"选择对话"))
    }
    @objc func selectRoute() {
        guard idle,route.binding == .idle,bridge.snapshot().0 == .idle else {refresh();return}
        let menu=NSMenu()
        let choices=(bridge.config?.profiles ?? []).map{($0.title+" · 本机暂存",RouteTarget.workspace($0.key))}+[("通用辅导 · AI 与本机助手",.standard)]
        for (i,entry) in choices.enumerated() {
            let item=NSMenuItem(title:entry.0,action:#selector(chooseRoute(_:)),keyEquivalent:"")
            item.target=self;item.tag=i;item.state=route.target==entry.1 ? .on:.off
            menu.addItem(item)
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:-3),in:routeButton)
    }
    @objc func chooseRoute(_ item:NSMenuItem) {
        guard idle,let profiles=bridge.config?.profiles,route.binding == .idle else {return}
        let t:RouteTarget = profiles.indices.contains(item.tag) ? .workspace(profiles[item.tag].key):.standard
        guard t != route.target else {return}
        if t == .standard {
            let alert=NSAlert()
            alert.messageText="切换到通用辅导？"
            alert.informativeText="不会带入私人对话的题库、提问或历史。草稿本仍共用，联网或使用外部助手时，点「看一眼」会把当前画布内的笔迹交给所选服务。"
            alert.addButton(withTitle:"取消");alert.addButton(withTitle:"切换")
            guard alert.runModal() == .alertSecondButtonReturn else {return}
        }
        let old=route
        if bridge.snapshot().0 == .idle,route.choose(t) {resetRoute(old)}
        refresh()
    }

    // A new session starts with the existing drawing excluded from automatic messages.
    // Manual reviews deliberately capture the whole visible viewport.
    func beginLocalAutomatic() {
        guard let g=generation,routeOK,bridge.snapshot().1,Installation.valid(draftURL),
              let editor=try? InkReview.editor(),let bytes=try? Data(contentsOf:draftURL),
              let ink=try? JSONDecoder().decode(InkReview.Draft.self,from:bytes),
              ink.viewport != nil,let active=activity,!active.blocked,active.remaining>0 else {
            temporary("仅手动查看。打开草稿本后可再开启自动辅导");return
        }
        initialInk=Set(ink.strokes);session=editor.session
        watched="";lastSent=revision();pendingRevision=""
        gate=AutoGate(limit:Int.max,delay:active.policy.delay,cooldown:0)
        gate.start(baseline:lastSent,now:uptime)
        // A candidate is a transient preview, never an unanswered manual item.
        // An older launch may have ended before its final refresh.
        let url=base.appendingPathComponent("candidate.json")
        if Installation.valid(url),
           let bytes=try? Data(contentsOf:url),let pending=try? JSONDecoder().decode(LocalBridge.Candidate.self,from:bytes),
           pending.generation != g,routeOK {LocalBridge.withdraw(base,generation:pending.generation)}
        temporary("仅将本轮新增的可见笔迹交给当前对话")
    }
    func postCandidate(_ frame:InkReview.Frame,generation:String) throws {
        try bridge.write(route,at:route.epoch) { dest in
            let candidate=LocalBridge.Candidate(generation:generation,session:session,source:frame.source,
                id:UUID().uuidString,time:Date().timeIntervalSince1970,png:frame.png,
                context:try LocalBridge.context(book?.current))
            try JSONEncoder().encode(candidate).write(to:dest.appendingPathComponent("candidate.json"),options:.atomic)
        }
    }
    func consumeReplies() {
        guard localProfile != nil,let activity, let book else {return}
        do {
            try bridge.write(route,at:route.epoch) { folder in
                let dir=folder.appendingPathComponent("events")
                guard FileManager.default.fileExists(atPath:dir.path) else {return}
                for url in try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil).sorted(by:{$0.path<$1.path}) where url.pathExtension=="json" {
                    guard Installation.valid(url) else {throw LocalBridge.Problem.unavailable}
                    let reply=try JSONDecoder().decode(LocalBridge.Reply.self,from:Data(contentsOf:url))
                    if let id=reply.lesson,!reply.summary.isEmpty {
                        try book.append(reply.summary,question:reply.question,lesson:id)
                    }
                    let status:TutorRequest.Status = reply.status=="quiet" ? .quiet : reply.status=="duplicate" ? .duplicate:.posted
                    if !activity.processed(reply.id) {
                        activity.finish(automatic:reply.automatic,elapsed:reply.seconds,
                            result:.success(status,correction:reply.correction,step:""),receipt:reply.id)
                    }
                    guard !activity.blocked else {throw LocalBridge.Problem.unavailable}
                    if status == .posted && !data.isEmpty {canVote=true}
                    try FileManager.default.removeItem(at:url)
                }
            }
        } catch {lookError="本机点评记录待同步，请检查当前对话和存储。"}
    }
}
