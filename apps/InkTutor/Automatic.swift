import AppKit

extension Tutor {
    var uptime: Double { ProcessInfo.processInfo.systemUptime }
    var support: URL {base.deletingLastPathComponent()}
    var draftURL: URL {support.appendingPathComponent("scratch.json")}
    var signalURL: URL {support.appendingPathComponent("scratch.stroke")}

    private func revision() -> String {
        guard let modified=try? signalURL.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
              (-45...0).contains(modified.timeIntervalSinceNow),
              let token=try? String(contentsOf:signalURL,encoding:.utf8),token.count==64 else {return ""}
        return token
    }

    func stopAutomatic(_ message: String) {
        gate.stop()
        if !message.isEmpty {temporary(message)}
        render()
    }

    func temporary(_ text:String) {
        feedback=text
        feedbackUntil=Date().addingTimeInterval(4)
    }

    @objc func toggleAutomatic() {
        if gate.enabled {
            stopAutomatic(busy ? "已停止自动辅导，已发出的请求仍会返回" : "自动辅导已停止")
            return
        }
        guard !busy && captures==0 else {return}
        if TutorMode.selected == .local {configure();return}
        guard (try? InkReview.canvasSize()) != nil else {
            lookError="请先按 ⌘D 打开草稿本，再开启自动辅导";render();return
        }
        let dialog=NSAlert()
        dialog.messageText="开启本次自动辅导？"
        let service=TutorMode.selected == .api ? "OpenAI API，会按量计费" : "ChatGPT，会使用 Codex 额度"
        dialog.informativeText="仅在 InkTeX 位于前台且草稿本打开时，停笔约 3.6 秒后发送当前可见区域的笔迹给 \(service)。\n\n每次开启最多自动发送 12 次，间隔至少 15 秒。没有需要提醒的内容时保持安静。点击「停止」或关闭草稿本即可结束。"
        dialog.addButton(withTitle:"取消")
        dialog.addButton(withTitle:"开启自动辅导")
        dialog.window.level = .modalPanel
        NSApp.activate(ignoringOtherApps:true)
        guard dialog.runModal() == .alertSecondButtonReturn else {return}
        lastSent=revision()
        gate.start(baseline:lastSent,now:uptime)
        lookError=""
        temporary("已开启，回到草稿本写下新笔迹后生效")
        render()
    }

    func pollAutomatic() {
        guard gate.enabled else {return}
        guard TutorMode.selected != .local,
              let pid=try? String(contentsOf:support.appendingPathComponent("scratch.pid"),encoding:.utf8),
              let number=Int32(pid),
              let app=NSRunningApplication(processIdentifier:number),
              app.bundleIdentifier=="io.github.inksuite.editor" else {
            stopAutomatic("草稿本已关闭，自动辅导已停止");return
        }
        let token=revision()
        progress=token.isEmpty || token==lastSent ? "等待草稿本中的新笔迹" : "已检测到新笔迹，等待停笔或发送间隔"
        var next=gate
        guard next.sample(token,now:uptime,busy:busy || captures>0) else {gate=next;return}
        do {
            let frame=try readFrame()
            guard frame.includesLatest, frame.source==token, revision()==token, !app.isTerminated, !app.isHidden else {
                _=gate.sample("",now:uptime,busy:false)
                return
            }
            gate=next
            lastSent=token
            lastFrame=frame; lastTap=Date()
            request(png:frame.png,automatic:true)
        } catch {
            stopAutomatic("未能读取当前笔迹，自动辅导已停止")
        }
    }

    func readFrame() throws -> InkReview.Frame {
        let size=try InkReview.canvasSize()
        guard FileManager.default.fileExists(atPath:draftURL.path) else {throw InkReview.Failure.empty}
        guard let data=try? Data(contentsOf:draftURL) else {throw InkReview.Failure.read}
        return try InkReview.capture(from:data,size:size)
    }
}
