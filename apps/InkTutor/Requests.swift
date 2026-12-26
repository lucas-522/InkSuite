import AppKit

extension Tutor {
    struct Manual {
        let text:String
        let frame:InkReview.Frame?
        let session:String?
    }

    func enqueue(_ item:Manual) {
        guard routeOK,online,queued==nil else {return}
        err="";lookError=""
        if busy {
            if TutorMode.selected != .desktop {queued=item;render()}
            return
        }
        if let expected=item.session, (try? InkReview.editor().session) != expected {
            lookError="画布已切换，已取消待发图片"
            lastFrame=nil
            render(); return
        }
        request(text:item.text,png:item.frame?.png)
    }

    func cancelPendingImage() {
        captureGeneration+=1
        if queued?.frame != nil {queued=nil;lastFrame=nil}
    }

    @objc func lookNow() {
        guard routeOK,captures==0,queued==nil else {refresh();return}
        guard let editor=try? InkReview.editor() else {
            lookError=InkReview.Failure.closed.rawValue;render();return
        }
        feedback="";lookError="";mergedUntil = .distantPast
        let pressed=Date(),generation=captureGeneration,ticket=route.epoch
        captures+=1
        render()
        func freeze() throws {
            defer {render()}
            let frame=try readFrame()
            guard routeOK,ticket==route.epoch,try InkReview.editor().session==editor.session else {throw InkReview.Failure.closed}
            if online && bridge.enabled && confirmedProvider != TutorMode.selected {
                let provider=TutorMode.selected
                let prompt=NSAlert()
                prompt.messageText="将这张共用画布交给 "+provider.shortName+"？"
                prompt.informativeText="请检查旧笔迹和被浮窗遮住的区域。本次选择的服务首次手动看图时确认。"
                let view=NSImageView(frame:NSRect(x:0,y:0,width:360,height:220))
                guard let image=NSImage(data:frame.png) else {throw InkReview.Failure.read}
                view.image=image;view.imageScaling = .scaleProportionallyUpOrDown
                prompt.accessoryView=view
                prompt.addButton(withTitle:"取消");prompt.addButton(withTitle:"继续")
                prompt.window.level = .modalPanel
                guard prompt.runModal() == .alertSecondButtonReturn else {return}
                guard routeOK,online,ticket==route.epoch,provider==TutorMode.selected,
                      captureGeneration==generation,try InkReview.editor().session==editor.session else {throw InkReview.Failure.closed}
                confirmedProvider=provider
            }
            lastSent=frame.source
            gate.manual(frame.source,now:uptime)
            if frame.matches(lastFrame,after:pressed.timeIntervalSince(lastTap)) {
                if autoInFlight {manualReceipt=true}
                else {mergedUntil=Date().addingTimeInterval(2)}
                return
            }
            if !online {
                try bridge.write(route,at:ticket) { dest in
                    try InkReview.save(frame,base:dest,pressed:pressed,
                        context:try LocalBridge.context(localProfile != nil ? book.current:nil))
                    if localProfile != nil {
                        if let g=self.generation {LocalBridge.withdraw(dest,generation:g)}
                        _=activity.reserve(automatic:false)
                    }
                }
            } else {
                enqueue(Manual(text:"",frame:frame,session:editor.session))
            }
            lastFrame=frame;lastTap=pressed
            DispatchQueue.main.asyncAfter(deadline:.now()+0.8) { [weak self] in
                if self?.lastTap == pressed {self?.lastFrame=nil}
            }
        }
        func capture(retry:Bool) {
            guard captureGeneration==generation else {captures-=1;render();return}
            do {try freeze()}
            catch InkReview.Failure.read where retry {
                // Viewport changes have a 220 ms debounce. Never take a stale fallback.
                DispatchQueue.main.asyncAfter(deadline:.now()+0.26) {capture(retry:false)}
                return
            }
            catch let error as InkReview.Failure {lookError=error.rawValue}
            catch {lookError="没能保存这一屏，请重试"}
            captures-=1
            render()
        }
        capture(retry:true)
    }

    func request(text:String="",png:Data?=nil,automatic:Bool=false) {
        let mode=TutorMode.selected
        guard online,routeOK,!busy,let activity,let book else {return}
        backupAvailable=false
        guard !mode.paired || mode.hasPairing(TutorMode.pairing) else {
            gate.stop();lookError="助手已断开，请在 AI 中重新配对";render();return
        }
        let ticket=route.epoch
        let lease:LocalBridge.Lease?
        do {lease=try bridge.authorize(route,at:ticket,network:true)}
        catch {gate.stop();lookError="接入方式正在切换，未发送";render();return}
        if mode == .desktop {
            guard !automatic else {gate.stop();return}
            busy=true;sendingText = !text.isEmpty;err="";lookError="";render()
            GeminiHandoff.send(text:text,png:png) { [self] ok in
                withExtendedLifetime(lease) {
                    busy=false;sendingText=false
                    guard ticket==route.epoch,routeOK else {refresh();return}
                    if ok {
                        temporary("已交给 Gemini Mac，请在那里确认发送和查看回复")
                    } else {
                        lastFrame=nil;lookError="Gemini Mac 未接收，请检查安装和签名"
                    }
                    render()
                }
            }
            return
        }
        let lesson=book.current, started=uptime
        if !automatic {_=activity.reserve(automatic:false)}
        autoInFlight=automatic;manualReceipt=false
        sendingText = !text.isEmpty
        busy=true;lookError="";err="";feedback="";render()
        DispatchQueue.global(qos:.userInitiated).async {
            let reply=withExtendedLifetime(lease) {
                TutorRequest.run(mode:mode,text:text,png:png,automatic:automatic,lesson:lesson?.payload)
            }
            DispatchQueue.main.async { [self] in
                activity.finish(automatic:automatic,elapsed:uptime-started,result:reply)
                busy=false;autoInFlight=false;sendingText=false
                guard ticket==route.epoch,routeOK else {queued=nil;refresh();return}
                if automatic && activity.remaining==0 {temporary("已达一小时上限，自动辅导已停止")}
                let next=queued
                queued=nil
                switch reply {
                case .failed(let message):
                    gate.stop()
                    cancelPendingImage()
                    lastFrame=nil
                    backupAvailable=mode.offersGoogleBackup
                    lookError=message+(next==nil ? "" : "，排队请求未发出")
                case .success(let status,let correction,let step):
                    if let lesson, book.active==lesson.id, !step.isEmpty {
                        do {try book.append(step,question:text,lesson:lesson.id)}
                        catch {lookError="本题进展未保存，请检查存储空间"}
                    }
                    switch status {
                    case .quiet:
                        if manualReceipt {temporary("看过了，继续。")}
                    case .duplicate:
                        if manualReceipt {
                            collapsed=false
                            index=max(0,items.count-1)
                            temporary("仍需留意上一条提醒")
                        }
                    case .posted:
                        if !text.isEmpty && edit.string.trimmingCharacters(in:.whitespacesAndNewlines)==text {
                            edit.string=""
                            if asking {toggleAsk()}
                        }
                        collapsed=false
                        refresh()
                        index=max(0,items.count-1)
                        canVote=true
                        if correction {temporary("请检查标出的推导步骤")}
                    }
                    if let next {enqueue(next)}
                }
                manualReceipt=false
                if automatic && next?.frame==nil {lastFrame=nil}
                render()
            }
        }
    }
}
