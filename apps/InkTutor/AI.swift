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
        case .subscription: return "ChatGPT 订阅 · Codex CLI"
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
    private let error = NSTextField(labelWithString: "")
    private var mode: TutorMode { TutorMode.allCases[menu.indexOfSelectedItem] }

    @objc private func update() {
        let enabled = mode == .api && erase.state == .off
        model.isEnabled = enabled
        field.isEnabled = enabled
        menu.isEnabled = erase.state == .off
        error.stringValue = ""
        switch mode {
        case .local:
            hint.stringValue = "问题和笔迹保存在本机，等待本地辅导程序处理。此模式不会自动调用 AI。"
        case .subscription:
            hint.stringValue = "先在终端运行 codex login，选择 ChatGPT 登录。使用 Codex 额度，每次独立提问。"
        case .api:
            hint.stringValue = "用你自己的 OpenAI API 账户按量付费。密钥仅保存到这台 Mac 的钥匙串。"
        }
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        alert.messageText = "InkTutor · AI 接入"
        alert.informativeText = "联网后，「提问」只发送输入的文字。「看一眼」只发送草稿本可见区域的笔迹。两种方式都需要手动发送。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 225))
        menu.addItems(withTitles: TutorMode.allCases.map { $0.label })
        menu.selectItem(at: TutorMode.allCases.firstIndex(of: .selected) ?? 0)
        menu.target = self
        menu.action = #selector(update)
        erase.target = self
        erase.action = #selector(update)
        menu.frame = NSRect(x: -2, y: 195, width: 364, height: 26)
        hint.frame = NSRect(x: 0, y: 143, width: 360, height: 46)
        hint.textColor = .secondaryLabelColor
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
        for v in [menu, hint, erase, error] as [NSView] { box.addSubview(v) }
        alert.accessoryView = box
        alert.window.level = .modalPanel
        update()
        defer { field.stringValue = "" }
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
    static func run(mode: TutorMode, text: String, png: Data?) -> String? {
        guard mode != .local else { return "请选择接入方式" }
        guard let python = ["/opt/homebrew/bin/python3.13", "/usr/local/bin/python3.13"].first(where: {
            FileManager.default.isExecutableFile(atPath: $0)
        }), let worker = Bundle.main.path(forResource: "ai_worker", ofType: "py") else {
            return "请检查 Python 3.13 和应用资源"
        }
        var payload = ["mode": mode.rawValue, "text": text]
        if let png { payload["png"] = png.base64EncodedString() }
        if mode == .api {
            guard let key = TutorKey.read() else { return "请在 AI 设置中检查 API Key" }
            payload["key"] = key
            payload["model"] = TutorMode.model
        }
        let task = Process(), input = Pipe(), output = Pipe()
        task.executableURL = URL(fileURLWithPath: python)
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
                if reply["ok"] as? Bool == true { return nil }
                return reply["error"] as? String ?? "未收到完整回复"
            }
        } catch {
            try? input.fileHandleForWriting.close()
        }
        return "AI 请求未完成，请检查环境"
    }
}
