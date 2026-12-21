import AppKit
import Security

enum TutorMode: String, CaseIterable {
    case local, subscription, api
    static var selected: TutorMode {
        get { TutorMode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .local }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "mode") }
    }
    static var model: String {
        get { UserDefaults.standard.string(forKey: "model") ?? "gpt-5.4-mini" }
        set { UserDefaults.standard.set(newValue, forKey: "model") }
    }
    var label: String {
        switch self {
        case .local: return "仅本机 · 本地队列"
        case .subscription: return "ChatGPT 订阅 · 内置 Codex"
        case .api: return "OpenAI API Key · 单独计费"
        }
    }
}

enum TutorKey {
    static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "io.github.inksuite.tutor",
        kSecAttrAccount as String: "OpenAI",
        kSecAttrSynchronizable as String: false
    ]

    static func read() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

    static func store(_ key: String) -> Bool {
        let change = [kSecValueData as String: Data(key.utf8)]
        let status = SecItemUpdate(query as CFDictionary, change as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        var item = query
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func remove() -> Bool {
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

final class TutorSettings: NSObject {
    private let alert = NSAlert()
    private let menu = NSPopUpButton()
    private let hint = NSTextField(wrappingLabelWithString: "")
    private let field = NSSecureTextField()
    private let model = NSTextField()
    private let erase = NSButton(checkboxWithTitle: "删除钥匙串中的 API Key 并切回本机", target: nil, action: nil)
    private let login = NSButton(title:"登录 ChatGPT", target:nil, action:nil)
    private let account = NSTextField(labelWithString:"")
    private var loginTask: Process?
    private var timer: Timer?
    private var started = Date.distantPast
    private let error = NSTextField(labelWithString: "")
    private var mode: TutorMode { TutorMode.allCases[menu.indexOfSelectedItem] }

    private func launch(check: Bool) {
        guard loginTask == nil, let cli=Bundle.main.url(forResource:"codex",withExtension:nil) else {return}
        let task=Process(), output=Pipe()
        task.executableURL=cli
        task.arguments=check ? ["login","status"] : ["login"]
        task.environment=["HOME":NSHomeDirectory(),"PATH":"/usr/bin:/bin:/usr/sbin:/sbin","LANG":"en_US.UTF-8"]
        task.currentDirectoryURL=FileManager.default.temporaryDirectory
        task.standardInput=FileHandle.nullDevice
        task.standardOutput=check ? output : FileHandle.nullDevice
        task.standardError=check ? output : FileHandle.nullDevice
        do {try task.run()} catch {account.stringValue="无法启动内置 Codex";return}
        loginTask=task
        started=Date()
        login.isEnabled=false
        menu.isEnabled=false
        erase.isEnabled=false
        alert.buttons.first?.isEnabled=false
        account.stringValue=check ? "正在检查登录状态…" : "请在浏览器完成登录…"
        let tick=Timer(timeInterval:0.2,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return}
            let expired = -self.started.timeIntervalSinceNow > (check ? 10 : 180)
            if task.isRunning && !expired {return}
            timer.invalidate()
            self.timer=nil
            self.loginTask=nil
            self.alert.buttons.first?.isEnabled=true
            self.menu.isEnabled=true
            self.erase.isEnabled=true
            self.login.isEnabled=true
            if task.isRunning {
                task.terminate()
                self.account.stringValue="登录超时，请重试"
                return
            }
            if !check {
                if task.terminationStatus==0 { self.launch(check:true) }
                else {self.account.stringValue="未完成登录，请重试"}
                return
            }
            let data=output.fileHandleForReading.readDataToEndOfFile()
            let logged=task.terminationStatus==0 && String(decoding:data,as:UTF8.self).contains("Logged in using ChatGPT")
            self.login.isEnabled = !logged
            self.account.stringValue=logged ? "已登录 ChatGPT" : "尚未通过 ChatGPT 登录"
        }
        timer=tick
        RunLoop.main.add(tick,forMode:.common)
        RunLoop.main.add(tick,forMode:.modalPanel)
    }

    @objc private func signIn() { launch(check:false) }

    @objc private func update() {
        login.isHidden=mode != .subscription
        account.isHidden=login.isHidden
        login.isEnabled=erase.state == .off
        let enabled = mode == .api && erase.state == .off
        model.isEnabled = enabled
        field.isEnabled = enabled
        menu.isEnabled = erase.state == .off
        error.stringValue = ""
        switch mode {
        case .local:
            hint.stringValue = "问题和笔迹保存在本机，等待本地辅导程序处理。此模式不会自动调用 AI。"
        case .subscription:
            hint.stringValue = "使用内置 Codex 登录，消耗订阅额度。登录与本机 Codex 共享，同一时间使用一个账号。"
            if erase.state == .off {launch(check:true)}
        case .api:
            hint.stringValue = "用你自己的 OpenAI API 账户按量付费。密钥仅保存到这台 Mac 的钥匙串。"
        }
    }

    func show(first: Bool = false) {
        NSApp.activate(ignoringOtherApps: true)
        alert.messageText = first ? "欢迎使用 InkTutor" : "InkTutor · AI 接入"
        alert.informativeText = "写作业和导出 PDF 无需登录。「提问」发送文字，「看一眼」发送当前草稿区域的笔迹。自动辅导需单独开启。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: first ? "稍后设置" : "取消")
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 265))
        menu.addItems(withTitles: TutorMode.allCases.map { $0.label })
        menu.selectItem(at: TutorMode.allCases.firstIndex(of: .selected) ?? 0)
        menu.target = self
        menu.action = #selector(update)
        erase.target = self
        erase.action = #selector(update)
        menu.frame = NSRect(x: -2, y: 235, width: 364, height: 26)
        hint.frame = NSRect(x: 0, y: 184, width: 360, height: 46)
        hint.textColor = .secondaryLabelColor
        login.target=self
        login.action = #selector(signIn)
        login.frame=NSRect(x:-4,y:147,width:143,height:30)
        account.frame=NSRect(x:145,y:151,width:215,height:22)
        account.font = .systemFont(ofSize:12)
        account.textColor = .secondaryLabelColor
        field.placeholderString = "留空以沿用已保存的密钥"
        model.stringValue = TutorMode.model
        for (label, control, y) in [("API Key", field as NSTextField, 109), ("API 模型", model, 75)] {
            let caption = NSTextField(labelWithString: label)
            caption.frame = NSRect(x: 0, y: CGFloat(y + 3), width: 70, height: 21)
            control.frame = NSRect(x: 76, y: CGFloat(y), width: 284, height: 25)
            box.addSubview(caption)
            box.addSubview(control)
        }
        erase.frame = NSRect(x: -2, y: 40, width: 360, height: 22)
        error.frame = NSRect(x: 0, y: 5, width: 360, height: 25)
        error.textColor = .systemRed
        for v in [menu, hint, login, account, erase, error] as [NSView] { box.addSubview(v) }
        alert.accessoryView = box
        alert.window.level = .modalPanel
        update()
        defer {
            timer?.invalidate()
            if let task=loginTask, task.isRunning { task.terminate() }
            field.stringValue = ""
        }
        while alert.runModal() == .alertFirstButtonReturn {
            if erase.state == .on {
                guard TutorKey.remove() else { error.stringValue = "删除失败，请检查钥匙串权限"; continue }
                TutorMode.selected = .local
                return
            }
            if mode == .api {
                let name = model.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard name.range(of: #"^[A-Za-z0-9_.:-]{1,120}$"#, options: .regularExpression) != nil else {
                    error.stringValue = "请填写 API 模型名称"; continue
                }
                if key.isEmpty {
                    guard TutorKey.read() != nil else { error.stringValue = "请先填写 API Key"; continue }
                } else {
                    guard key.range(of: #"^[!-~]{8,512}$"#, options: .regularExpression) != nil,
                          TutorKey.store(key) else { error.stringValue = "请检查密钥格式或钥匙串权限"; continue }
                }
                TutorMode.model = name
            }
            TutorMode.selected = mode
            return
        }
    }
}

enum TutorRequest {
    enum Outcome { case posted, quiet, failed(String) }
    static func run(mode: TutorMode, text: String, png: Data?, automatic: Bool) -> Outcome {
        guard mode != .local else { return .failed("请选择接入方式") }
        guard let python=Bundle.main.resourceURL?.appendingPathComponent("python/bin/python3.13"),
              FileManager.default.isExecutableFile(atPath:python.path),
              let worker=Bundle.main.path(forResource:"ai_worker",ofType:"py") else {
            return .failed("缺少运行环境，请重新安装 InkSuite")
        }
        var payload: [String:Any] = ["mode": mode.rawValue, "text": text, "automatic":automatic]
        if let png { payload["png"] = png.base64EncodedString() }
        if mode == .api {
            guard let key = TutorKey.read() else { return .failed("请在 AI 设置中检查 API Key") }
            payload["key"] = key
            payload["model"] = TutorMode.model
        }
        let task = Process(), input = Pipe(), output = Pipe()
        task.executableURL = python
        task.arguments = ["-I", "-B", worker]
        task.environment = ["HOME": NSHomeDirectory(), "LANG": "en_US.UTF-8", "PATH": "/usr/bin:/bin"]
        task.standardInput = input
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        do {
            let data = try JSONSerialization.data(withJSONObject: payload)
            try task.run()
            try input.fileHandleForWriting.write(contentsOf: data)
            try input.fileHandleForWriting.close()
            let result = output.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            if task.terminationStatus == 0, let reply = try JSONSerialization.jsonObject(with: result) as? [String: Any] {
                if reply["ok"] as? Bool == true { return .posted }
                if reply["quiet"] as? Bool == true { return .quiet }
                return .failed(reply["error"] as? String ?? "未收到完整回复")
            }
        } catch {
            try? input.fileHandleForWriting.close()
        }
        return .failed("AI 请求未完成，请检查环境")
    }
}
