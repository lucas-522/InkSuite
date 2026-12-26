import AppKit
import Security

enum TutorMode: String, CaseIterable {
    case local, subscription, agy, api, deepseek, gemini, desktop, antigravity, mcp
    var offersGoogleBackup:Bool {self == .subscription || self == .api}
    var paired:Bool { self == .mcp || self == .antigravity }

    // Never carry a pairing over to another app launch.
    static var pairing = ""
    static var selected: TutorMode {
        get {
            let saved = TutorMode(rawValue: UserDefaults.standard.string(forKey:"mode") ?? "") ?? .local
            return saved.paired && pairing.isEmpty ? .local : saved
        }
        set {
            if !newValue.paired { pairing = "" }
            UserDefaults.standard.set(newValue.rawValue, forKey:"mode")
        }
    }
    var provider:String? {
        switch self {
        case .api: return "OpenAI"
        case .deepseek: return "DeepSeek"
        case .gemini: return "Gemini"
        default: return nil
        }
    }
    var shortName:String {
        switch self {
        case .local: return "仅本机"
        case .subscription: return "订阅"
        case .mcp: return "Qoder"
        case .desktop: return "Gemini Mac"
        case .antigravity: return "AGY MCP"
        case .agy: return "AGY 直连"
        default: return provider!
        }
    }
    var label:String {
        switch self {
        case .local: return "仅本机 · 本地队列"
        case .subscription: return "ChatGPT 订阅 · 内置 Codex"
        case .agy: return "Google Antigravity · 直连（CLI）"
        case .desktop: return "Gemini Desktop · 在 Mac 应用中打开"
        case .antigravity: return "Google Antigravity · 本机 MCP"
        case .mcp: return "Qoder 等助手 · 本机 MCP"
        default: return shortName + " API Key · 单独计费"
        }
    }
    var costNote:String {
        switch self {
        case .subscription: return "ChatGPT，会使用 Codex 额度"
        case .agy: return "Google Antigravity，使用 CLI 已登录账号的额度，关闭额外 AI 积分"
        case .antigravity: return "Antigravity MCP 助手，可能使用云端服务及其额度"
        case .mcp: return "Qoder 助手，可能使用云端服务及其额度"
        default: return shortName+" API，会按服务规则计费"
        }
    }
    var modelPreference:String { self == .api ? "model" : "model." + rawValue }
    static func validModel(_ value:String) -> Bool {
        value.range(of:#"^[A-Za-z0-9_.:-]{1,120}\z"#,options:.regularExpression) != nil &&
            !["sk-","aiza","aq.","bearer","ya29."].contains(where:value.lowercased().hasPrefix)
    }
    var model:String {
        if let saved=UserDefaults.standard.string(forKey:modelPreference),Self.validModel(saved) {return saved}
        switch self {
        case .api: return "gpt-5.4-mini"
        case .deepseek: return "deepseek-flash"
        case .gemini: return "gemini-helium"
        default: return ""
        }
    }
    func hasPairing(_ code:String,home:URL=FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        guard paired,code.range(of:#"^[a-f0-9]{10}\z"#,options:.regularExpression) != nil else {return false}
        let root=home.appendingPathComponent("Library/Application Support/InkSuite/MCP")
        let path=root.appendingPathComponent((self == .antigravity ? "a-":"m-")+code+".sock")
        var d=stat(),s=stat()
        return root.resolvingSymlinksInPath().path == root.path &&
            lstat(root.path,&d)==0 && d.st_uid==getuid() && d.st_mode & 0o077 == 0 &&
            lstat(path.path,&s)==0 && s.st_mode & S_IFMT == S_IFSOCK && s.st_uid==getuid()
    }
    func validKey(_ value:String) -> Bool {
        guard provider != nil, value.range(of:#"^[!-~]{8,512}\z"#,options:.regularExpression) != nil else {return false}
        let s=value.lowercased()
        if self == .gemini {return !s.hasPrefix("sk-")}
        if self == .deepseek && (s.hasPrefix("sk-proj-") || s.hasPrefix("sk-svcacct-")) {return false}
        return !s.hasPrefix("aiza") && !s.hasPrefix("aq.")
    }
}

struct TutorKey {
    let account:String
    var query: [String: Any] { [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "io.github.inksuite.tutor",
        kSecAttrAccount as String: account,
        kSecAttrSynchronizable as String: false
    ] }

    func read() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

    func store(_ key: String) -> Bool {
        let change = [kSecValueData as String: Data(key.utf8)]
        let status = SecItemUpdate(query as CFDictionary, change as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        var item = query
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func remove() -> Bool {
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

    private let agyInfo=NSTextField(wrappingLabelWithString:"")
    private var lastMode:TutorMode?
    private let pairing=NSTextField()
    private let copyMCP=NSButton(title:"复制 MCP 配置",target:nil,action:nil)
    private let fields=[NSTextField(labelWithString:"API Key"),NSTextField(labelWithString:"API 模型")]

    static func mcpConfig(resources:URL,mode:TutorMode) throws -> String {
        guard mode.paired else {throw CocoaError(.fileReadUnsupportedScheme)}
        let server:[String:Any]=["command":resources.appendingPathComponent("python/bin/python3.13").path,
            "args":["-I","-B",resources.appendingPathComponent("ink_mcp.py").path,mode.rawValue]]
        let data=try JSONSerialization.data(withJSONObject:["mcpServers":["inksuite":server]],
                                              options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
        return String(decoding:data,as:UTF8.self)
    }
    @objc private func copyConfig() {
        guard let res=Bundle.main.resourceURL,let config=try? Self.mcpConfig(resources:res,mode:mode) else {return}
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(config,forType:.string) {copyMCP.title="已复制 MCP 配置"}
    }

    @objc private func update() {
        if mode != lastMode {
            alert.window.makeFirstResponder(nil)
            field.stringValue=""
            pairing.stringValue=mode == .selected ? TutorMode.pairing : ""
            copyMCP.title="复制 MCP 配置"
            model.stringValue=mode.model
            erase.state = .off
            lastMode=mode
        }
        agyInfo.isHidden=mode != .agy
        let api=mode.provider != nil
        for view in fields+[field,model] {view.isHidden = !api}
        erase.isHidden = !api
        erase.title="删除 \(mode.shortName) 密钥并切回仅本机"
        model.isEnabled = erase.state == .off
        field.isEnabled = erase.state == .off
        menu.isEnabled = erase.state == .off
        login.isHidden=mode != .subscription
        account.isHidden=login.isHidden
        pairing.isHidden = !mode.paired
        copyMCP.isHidden=pairing.isHidden
        error.stringValue = ""
        switch mode {
        case .local:
            hint.stringValue = "问题和笔迹保存在本机，等待本地辅导程序处理。此模式不会自动调用 AI。"
        case .subscription:
            hint.stringValue = "使用内置 Codex 登录，消耗订阅额度。登录与本机 Codex 共享，同一时间使用一个账号。"
            launch(check:true)
        case .agy:
            agyInfo.stringValue = AntigravityInstall.trusted ?
                "已验证 Google 签名 · Gemini Neon (Medium)\n\n首次使用需在官方 CLI 登录。请求会单独启动，CLI 可能保留会话记录。保存后点「看一眼」即可检查，停笔点评需另行开启。" :
                "请先安装官方 Antigravity CLI 到 ~/.gemini/bin/agy 并完成登录。未找到程序或签名不符时不会发送。"
            hint.stringValue = "使用本机 Antigravity CLI 账号，文字和笔迹交给 Google。无需 API Key 或配对，关闭额外 AI 积分。"
        case .desktop:
            hint.stringValue = "手动将当前笔迹或问题交给 Gemini Mac，在那里确认发送和查看回复。不附题、不自动发图，无需 API Key。"
        case .mcp, .antigravity:
            hint.stringValue = "在 \(mode.shortName) 配置服务并调用 ink_pair，填入连接码。助手须调用 ink_next 接收请求，可能发往云端。"
        default:
            hint.stringValue = "问题和笔迹只发往 \(mode.shortName) API，按该服务计费。请填对应密钥，按服务分开保存在本机钥匙串。"
        }
    }

    func show(first: Bool = false, offerBackup:Bool = false) {
        NSApp.activate(ignoringOtherApps: true)
        alert.messageText = first ? "欢迎使用 InkTutor" : "InkTutor · AI 接入"
        alert.informativeText = "写作业和导出 PDF 无需登录。「提问」发送文字，「看一眼」发送当前草稿区域的笔迹。自动辅导需单独开启。"
        if offerBackup {
            alert.messageText="选择备用辅导服务"
            alert.informativeText="保存后生效，不会补发之前的问题或图片。请重新点「看一眼」或发送文字。自动辅导和附题需重新开启。"
        }
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: first ? "稍后设置" : "取消")
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 279))
        menu.addItems(withTitles: TutorMode.allCases.map { $0.label })
        menu.selectItem(at: TutorMode.allCases.firstIndex(of: offerBackup ? .agy : .selected) ?? 0)
        menu.target = self
        menu.action = #selector(update)
        erase.target = self
        erase.action = #selector(update)
        menu.frame = NSRect(x: -2, y: 249, width: 364, height: 26)
        hint.frame = NSRect(x: 0, y: 181, width: 360, height: 62)
        hint.textColor = .secondaryLabelColor
        login.target=self
        login.action = #selector(signIn)
        login.frame=NSRect(x:-4,y:147,width:143,height:30)
        account.frame=NSRect(x:145,y:151,width:215,height:22)
        account.font = .systemFont(ofSize:12)
        account.textColor = .secondaryLabelColor
        field.placeholderString = "留空以沿用已保存的密钥"
        pairing.placeholderString="10 位连接码，重启后重新配对"
        pairing.stringValue=TutorMode.pairing
        pairing.frame=NSRect(x:0,y:103,width:310,height:25)
        copyMCP.target=self
        copyMCP.action=#selector(copyConfig)
        copyMCP.frame=NSRect(x:-4,y:145,width:180,height:26)
        agyInfo.frame=NSRect(x:0,y:46,width:360,height:124)
        box.addSubview(agyInfo)
        box.addSubview(copyMCP);box.addSubview(pairing)
        for (label, control, y) in [(fields[0], field as NSTextField, 109), (fields[1], model, 75)] {
            label.frame = NSRect(x: 0, y: CGFloat(y + 3), width: 70, height: 21)
            control.frame = NSRect(x: 76, y: CGFloat(y), width: 284, height: 25)
            box.addSubview(label)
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
            if mode == .agy && !AntigravityInstall.trusted {
                error.stringValue="未找到签名匹配的官方 Antigravity CLI";continue
            }
            if mode == .desktop && GeminiHandoff.application == nil {
                error.stringValue="未找到签名匹配的 Gemini Mac 应用";continue
            }
            if mode.paired {
                let code=pairing.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
                guard code.range(of:#"^[a-f0-9]{10}\z"#,options:.regularExpression) != nil else {
                    error.stringValue="请填助手 ink_pair 显示的 10 位连接码";continue
                }
                guard mode.hasPairing(code) else {error.stringValue="找不到对应助手，请重新调用 ink_pair";continue}
                TutorMode.pairing=code
            }
            if let provider=mode.provider, erase.state == .on {
                guard TutorKey(account:provider).remove() else { error.stringValue = "删除失败，请检查钥匙串权限"; continue }
                TutorMode.selected = .local
                return
            }
            if let provider=mode.provider {
                let vault=TutorKey(account:provider)
                let name = model.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard TutorMode.validModel(name) else {
                    error.stringValue = "请填写 API 模型名称"; continue
                }
                if key.isEmpty {
                    guard vault.read().map(mode.validKey) == true else { error.stringValue = "请先填写 API Key"; continue }
                } else {
                    guard mode.validKey(key), vault.store(key) else { error.stringValue = "请检查密钥格式或钥匙串权限"; continue }
                }
                UserDefaults.standard.set(name,forKey:mode.modelPreference)
            }
            TutorMode.selected = mode
            return
        }
    }
}

enum AntigravityInstall {
    static let cli=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/bin/agy")
    static var trusted:Bool {
        guard FileManager.default.isExecutableFile(atPath:cli.path) else {return false}
        var code:SecStaticCode?, rule:SecRequirement?
        let spec="anchor apple generic and identifier \"cli\" and certificate leaf[subject.OU] = \"EQHXZ8M8AV\""
        let flags=SecCSFlags(rawValue:0)
        guard SecStaticCodeCreateWithPath(cli as CFURL,flags,&code)==errSecSuccess,let code,
              SecRequirementCreateWithString(spec as CFString,flags,&rule)==errSecSuccess,let rule else {return false}
        return SecStaticCodeCheckValidity(code,flags,rule)==errSecSuccess
    }
}

// Gemini for Mac accepts documents. The app owns submission and the subsequent reply.
enum GeminiHandoff {
    static let identifier="com.google.GeminiMacOS"
    static var application:URL? {
        guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:identifier),
              trusted(url) else {return nil}
        return url
    }
    static func trusted(_ url:URL) -> Bool {
        var code:SecStaticCode?, rule:SecRequirement?
        let spec="anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"EQHXZ8M8AV\""
        let flags=SecCSFlags(rawValue:0)
        guard SecStaticCodeCreateWithPath(url as CFURL,flags,&code)==errSecSuccess,let code,
              SecRequirementCreateWithString(spec as CFString,flags,&rule)==errSecSuccess,let rule else {return false}
        return SecStaticCodeCheckValidity(code,flags,rule)==errSecSuccess
    }

    // Only generated files, never user-chosen paths. A later launch also retires stale copies.
    static let folder=FileManager.default.temporaryDirectory.appendingPathComponent("io.github.inksuite.gemini")
    static func clean(before:Date,at dir:URL=folder) {
        var s=stat()
        guard lstat(dir.path,&s)==0,s.st_uid==getuid(),s.st_mode & S_IFMT == S_IFDIR,s.st_mode & 0o077==0,
              let files=try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) else {return}
        for f in files where ["png","txt"].contains(f.pathExtension) && UUID(uuidString:f.deletingPathExtension().lastPathComponent) != nil {
            if let attrs=try? f.resourceValues(forKeys:[.contentModificationDateKey,.isRegularFileKey]),
               attrs.isRegularFile==true,let stamp=attrs.contentModificationDate,stamp<before {
                try? FileManager.default.removeItem(at:f)
            }
        }
    }
    static func prepare(text:String,png:Data?,at dir:URL=folder) throws -> URL {
        guard text.isEmpty == (png != nil), png?.isEmpty != true else {throw CocoaError(.fileWriteUnknown)}
        let fm=FileManager.default
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var info=stat()
        guard lstat(dir.path,&info)==0,info.st_uid==getuid(),info.st_mode & S_IFMT == S_IFDIR,
              info.st_mode & 0o077==0 else {throw CocoaError(.fileWriteNoPermission)}
        let url=dir.appendingPathComponent(UUID().uuidString).appendingPathExtension(png==nil ? "txt":"png")
        let fd=open(url.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0o600)
        guard fd>=0 else {throw CocoaError(.fileWriteNoPermission)}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        do {
            try handle.write(contentsOf:png ?? Data(text.utf8))
            try handle.close()
        } catch {
            try? fm.removeItem(at:url)
            throw error
        }
        return url
    }
    static func send(text:String,png:Data?,completion:@escaping (Bool)->Void) {
        guard let app=application,let doc=try? prepare(text:text,png:png) else {completion(false);return}
        NSWorkspace.shared.open([doc],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()) { running,error in
            let ok=error==nil && running?.bundleIdentifier==identifier
            DispatchQueue.main.async {
                DispatchQueue.main.asyncAfter(deadline:.now()+(ok ? 180:0)) {try? FileManager.default.removeItem(at:doc)}
                completion(ok)
            }
        }
    }
}

enum TutorRequest {
    enum Status { case posted, quiet, duplicate }
    enum Outcome { case success(Status, correction:Bool, step:String), failed(String) }
    static func run(mode: TutorMode, text: String, png: Data?, automatic: Bool,
                    lesson:[String:Any]?) -> Outcome {
        guard mode != .local && mode != .desktop else { return .failed("请选择接入方式") }
        guard let python=Bundle.main.resourceURL?.appendingPathComponent("python/bin/python3.13"),
              FileManager.default.isExecutableFile(atPath:python.path),
              let worker=Bundle.main.path(forResource:"ai_worker",ofType:"py") else {
            return .failed("缺少运行环境，请重新安装 InkSuite")
        }
        var payload: [String:Any] = ["mode": mode.rawValue, "text": text, "automatic":automatic]
        if let lesson { payload["lesson"] = lesson }
        if let png { payload["png"] = png.base64EncodedString() }
        if let provider=mode.provider {
            guard let key = TutorKey(account:provider).read(), mode.validKey(key) else {
                return .failed("请在 AI 设置中检查 "+provider+" 密钥")
            }
            payload["key"] = key
            payload["model"] = mode.model
        } else if mode.paired {
            payload["pairing"]=TutorMode.pairing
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
                let correction = reply["correction"] as? Bool == true
                let step = reply["step"] as? String ?? ""
                if reply["ok"] as? Bool == true { return .success(.posted,correction:correction,step:step) }
                if reply["duplicate"] as? Bool == true { return .success(.duplicate,correction:correction,step:step) }
                if reply["quiet"] as? Bool == true && !correction { return .success(.quiet,correction:false,step:step) }
                return .failed(reply["error"] as? String ?? "未收到完整回复")
            }
        } catch {
            try? input.fileHandleForWriting.close()
        }
        return .failed("AI 请求未完成，请检查环境")
    }
}
