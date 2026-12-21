import AppKit

// Route into the same editor process. No second writer for the assignment file.
let app = NSApplication.shared
let bundle = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("InkTeX.app")
let cfg = NSWorkspace.OpenConfiguration()
cfg.arguments = ["--board"]
cfg.activates = true
NSWorkspace.shared.openApplication(at: bundle, configuration: cfg) { editor, error in
    if editor != nil {
        DistributedNotificationCenter.default().postNotificationName(
            .init("io.github.inksuite.showBoard"), object: nil, userInfo: nil, deliverImmediately: true)
    } else {
        let alert = NSAlert()
        alert.messageText = "无法打开 InkTeX"
        alert.informativeText = "请把 InkBoard 和 InkTeX 放在同一个文件夹。"
        alert.runModal()
    }
    NSApp.terminate(nil)
}
app.run()
