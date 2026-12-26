import Cocoa
import UniformTypeIdentifiers

/// Each checkpoint contains the previous complete file, including ink.
enum Archive {
    static let maxBytes = 128 * 1024 * 1024
    private static let retention = 12
    private static var last = [URL: Date]()

    static func checked(_ bytes: Data) throws -> Data {
        guard bytes.count <= maxBytes else { throw Issue("超过 128 MiB，请拆分内容。原文件已保留。") }
        return bytes
    }

    static func read(_ file:URL) throws -> String {
        guard let n=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize,n<=maxBytes else {
            throw Issue("文件超过 128 MiB，请拆分后打开")
        }
        let bytes=try checked(Data(contentsOf:file))
        guard let str=String(data:bytes,encoding:.utf8), !str.isEmpty else {
            throw Issue("文件为空或无法按 UTF-8 读取，已保留原文件。")
        }
        return str
    }

    private static func directory(_ file: URL) -> URL {
        file.deletingLastPathComponent().appendingPathComponent("History", isDirectory:true)
            .appendingPathComponent(file.deletingPathExtension().lastPathComponent,isDirectory:true)
    }

    static func save(_ bytes: Data, to file: URL, checkpoint: Bool) throws {
        let valid = try checked(bytes)
        let now = Date()
        if checkpoint || now.timeIntervalSince(last[file] ?? .distantPast) >= 300 {
            if fm.fileExists(atPath:file.path) {
                let root = directory(file)
                try fm.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier:"en_US_POSIX")
                formatter.dateFormat = "yyyy-MM-dd HH-mm-ss-SSS"
                let name = "Ink-" + formatter.string(from:now) + "-" + String(UUID().uuidString.prefix(8)) + ".json"
                try fm.copyItem(at:file,to:root.appendingPathComponent(name))
                let files = try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)
                    .filter { $0.lastPathComponent.hasPrefix("Ink-") && $0.pathExtension == "json" }
                    .sorted { $0.lastPathComponent > $1.lastPathComponent }
                for old in files.dropFirst(retention) { try? fm.removeItem(at:old) }
            }
            last[file] = now
        }
        try valid.write(to:file,options:.atomic)
    }

    static func select(_ file:URL, window:NSWindow, reply:@escaping(Any?,String?)->Void) {
        let panel = NSOpenPanel()
        panel.title = file.lastPathComponent == "scratch.json" ? "恢复草稿本快照" : "恢复作业快照"
        panel.message = "选择要恢复的 JSON 文件。确认前不会修改当前内容。"
        panel.directoryURL = directory(file)
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for:window) { result in
            guard result == .OK, let url=panel.url else { reply("",nil);return }
            do {
                reply(try read(url),nil)
            } catch { reply(nil,error.localizedDescription) }
        }
    }
}
