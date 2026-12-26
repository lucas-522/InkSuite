import AppKit

extension Tutor {
    var uptime: Double { ProcessInfo.processInfo.systemUptime }
    var support: URL {Installation.library}
    var draftURL: URL {support.appendingPathComponent("scratch.json")}
    var signalURL: URL {support.appendingPathComponent("scratch.stroke")}

    // An observed stroke may wait out cooldown only while the exact same editor
    // session, foreground view and saved revision remain eligible.
    func revision() -> String {
        guard let modified=try? signalURL.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
              let raw=try? String(contentsOf:signalURL,encoding:.utf8) else {watched="";return ""}
        let fields=raw.split(separator:" ")
        let age = -modified.timeIntervalSinceNow
        guard fields.count==2, fields[0].count==64, age>=0, age<=660,
              (age<=45 || watched==raw) else {watched="";return ""}
        watched=raw
        inkHint=String(fields[1])
        return String(fields[0])
    }

    func stopAutomatic(_ message: String) {
        if let g=generation {LocalBridge.withdraw(base,generation:g)}
        gate.stop()
        cancelPendingImage()
        session=""
        watched=""
        if !message.isEmpty {temporary(message)}
        render()
    }

    func temporary(_ text:String) {
        feedback=text
        feedbackUntil=Date().addingTimeInterval(4)
    }

    @objc func toggleAutomatic() {
        if gate.enabled {
            stopAutomatic(queued?.frame != nil ? "已停自动并取消待发图片" : busy ? "已停止自动辅导，已发出的请求仍会返回" : "自动辅导已停止")
            return
        }
        guard !busy && captures==0 else {return}
        guard routeOK else {refresh();return}
        if localProfile != nil {beginLocalAutomatic();render();return}
        if !online {configure();return}
        guard TutorMode.selected != .desktop else {temporary("Gemini Mac 仅支持手动交接");render();return}
        if TutorMode.selected.paired && !TutorMode.selected.hasPairing(TutorMode.pairing) {
            temporary("助手已断开，请在 AI 中重新配对");render();return
        }
        guard !activity.blocked, activity.remaining>0 else {
            lookError=activity.blocked ? "用量文件异常，已暂停自动辅导" : "已达滚动一小时上限，仍可手动查看"
            render();return
        }
        guard let editor=try? InkReview.editor() else {
            lookError="请先按 ⌘D 打开草稿本，再开启自动辅导";render();return
        }
        let dialog=NSAlert()
        dialog.messageText="开启本次自动辅导？"
        let service=TutorMode.selected.costNote
        let context=book.current.map{"同时发送「\($0.title)」的题目、偏好及最近摘要。"} ?? ""
        dialog.informativeText="\(activity.policy.mode.summary)\n\n停笔后会把当前画布的全部笔迹（含之前写的内容）发给 \(service)。\(context)\n\n滚动一小时还可自动尝试 \(activity.remaining) 次，手动另计。没有提示也可能产生用量。移动画布或切走窗口会取消等待。"
        dialog.addButton(withTitle:"取消")
        dialog.addButton(withTitle:"开启自动辅导")
        dialog.window.level = .modalPanel
        NSApp.activate(ignoringOtherApps:true)
        guard dialog.runModal() == .alertSecondButtonReturn else {return}
        guard routeOK,online,(try? InkReview.editor().session)==editor.session else {
            stopAutomatic("草稿本已经切换，请重新开启");return
        }
        session=editor.session
        watched=""
        lastSent=revision()
        // AutoGate tracks stable revisions only. Activity owns the rolling limit.
        gate=AutoGate(limit:Int.max,delay:activity.policy.delay,cooldown:0)
        gate.start(baseline:lastSent,now:uptime)
        lookError=""
        temporary("已开启，回到草稿本写下新笔迹后生效")
        render()
    }

    func pollAutomatic() {
        guard gate.enabled else {return}
        guard routeOK,let activity,(online || generation != nil),let editor=try? InkReview.editor(),
              editor.session==session else {
            stopAutomatic("草稿本已关闭或已切换，自动辅导已停止");return
        }
        guard !activity.blocked,activity.remaining>0 else {
            stopAutomatic("自动辅导已暂停，请查看用量");return
        }
        if generation != nil && (pending>0 || localTextPending) {progress="优先等待手动请求的回复";return}
        if generation != nil && !connected {stopAutomatic("对话连接已中断，自动查看已暂停");return}
        guard editor.app.isActive else {
            watched=""
            _=gate.sample("",now:uptime,busy:false)
            progress="回到草稿本后等待新笔迹"
            return
        }
        let token=revision()
        let wait=activity.wait
        if token.isEmpty || token==lastSent {
            progress="等待草稿本中的新笔迹"
        } else {
            let hint = inkHint=="revision" ? "多次擦改" : inkHint=="line" ? "已换行" : "有新笔迹"
            let countdown=Int(ceil(min(86400,wait)))
            progress = wait>0 ? "\(hint) · 冷却 \(countdown) 秒，可手动查看" : "\(hint) · 等待停笔"
        }
        let extra = inkHint=="small" && activity.policy.mode == .balanced ? 4.0:0.0
        if token != pendingRevision {
            pendingRevision=token
            stableSince=uptime
        }
        if uptime-stableSince>35 && wait>0 && !token.isEmpty && token != lastSent {
            progress="需要提示时，可直接点「看一眼」"
        }
        var next=gate
        let deferSend=busy || captures>0 || queued != nil || wait>0 || uptime-stableSince<activity.policy.delay+extra
        guard next.sample(token,now:uptime,busy:deferSend) else {gate=next;return}
        do {
            let frame=try readFrame(excluding:generation != nil ? initialInk:[])
            guard frame.includesLatest, frame.source==token, revision()==token,
                  editor.app.isActive, !editor.app.isTerminated, !editor.app.isHidden,
                  (try? InkReview.editor().session)==session else {
                _=gate.sample("",now:uptime,busy:false)
                return
            }
            if let g=generation {
                guard !FileManager.default.fileExists(atPath:base.appendingPathComponent("candidate.json").path) else {return}
                guard activity.reserve(automatic:true) else {stopAutomatic("自动预算不可用，已停止");return}
                try postCandidate(frame,generation:g)
                gate=next;lastSent=token
                if activity.remaining==0 {gate.stop();temporary("已达本小时上限，仍可手动提问")}
                return
            }
            guard online,activity.reserve(automatic:true) else {
                stopAutomatic("自动预算不可用，已停止");return
            }
            gate=next
            lastSent=token
            lastFrame=frame
            lastTap=Date()
            if activity.remaining==0 {gate.stop()}
            request(png:frame.png,automatic:true)
        } catch InkReview.Failure.empty {
            gate.manual(token,now:uptime);lastSent=token
        } catch {
            stopAutomatic("当前画布未就绪，自动辅导已停止")
        }
    }

    func readFrame(excluding prior:Set<InkReview.Draft.Stroke> = []) throws -> InkReview.Frame {
        let editor=try InkReview.editor()
        let marker=support.appendingPathComponent("scratch.ready")
        guard Installation.valid(marker),Installation.valid(draftURL),let saved=try? String(contentsOf:marker,encoding:.utf8),
              let data=try? Data(contentsOf:draftURL) else {throw InkReview.Failure.read}
        let frame=try InkReview.captureSaved(from:data,excluding:prior)
        guard frame.source==saved, (try? String(contentsOf:marker,encoding:.utf8))==saved,
              try InkReview.editor().session==editor.session else {throw InkReview.Failure.read}
        return frame
    }
}
