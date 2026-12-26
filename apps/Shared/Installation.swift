import AppKit
import Darwin

/// Optional per-user registration. Nothing in an app bundle or a document selects an inbox.
struct LocalRegistration: Codable, Equatable {
    struct Profile: Codable, Equatable {
        let key, title, folder:String
    }
    let schema:Int
    let installation, library, sessionRoot, switchRoot:String
    let profiles:[Profile]
    var keys:[String] { profiles.map(\.key) }
    func valid(home:URL, install:URL) -> Bool {
        let paths=[installation,sessionRoot,switchRoot]+profiles.map(\.folder)
        return schema==1 && installation==install.path &&
            library.range(of:"^[A-Za-z][A-Za-z0-9_-]{0,63}$",options:.regularExpression) != nil &&
            !keys.isEmpty && Set(keys).count==keys.count &&
            Set(profiles.map(\.folder)).count==keys.count &&
            profiles.allSatisfy{!$0.key.isEmpty && !$0.title.isEmpty && $0.title.count<=24} &&
            paths.allSatisfy{p in
                p.hasPrefix(home.path+"/") &&
                URL(fileURLWithPath:p).standardizedFileURL.resolvingSymlinksInPath().path==p &&
                Installation.valid(URL(fileURLWithPath:p),directory:true)
            }
    }
}

enum Installation {
    #if INK_PANEL_TEST
    static let home=FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    #else
    static let home=FileManager.default.homeDirectoryForCurrentUser
    #endif
    static let parent=Bundle.main.bundleURL.resolvingSymlinksInPath().deletingLastPathComponent()
    static let systemRoot=home.appendingPathComponent("Library/Application Support")
    static let standard=systemRoot.appendingPathComponent("InkSuite")
    static let config=standard.appendingPathComponent("LocalBridge.json")
    static var registration:LocalRegistration?
    static var library:URL {systemRoot.appendingPathComponent(registration?.library ?? "InkSuite")}
    static var blocked=false

    static func valid(_ file:URL,directory:Bool=false,optional:Bool=false) -> Bool {
        var info=stat()
        if lstat(file.path,&info) != 0 {return optional && errno==ENOENT}
        let kind=info.st_mode & S_IFMT
        return info.st_uid==getuid() && (directory ? kind==S_IFDIR : kind==S_IFREG && info.st_nlink==1) &&
            file.resolvingSymlinksInPath().path==file.standardizedFileURL.path
    }
    static func read(_ url:URL,home:URL,install:URL) throws -> LocalRegistration? {
        var s=stat()
        if lstat(url.path,&s) != 0 && errno==ENOENT {return nil}
        guard valid(url), s.st_mode & 0o077 == 0, s.st_size < 65536 else {throw CocoaError(.fileReadNoPermission)}
        let value=try JSONDecoder().decode(LocalRegistration.self,from:Data(contentsOf:url))
        guard value.valid(home:home,install:install) else {throw CocoaError(.fileReadCorruptFile)}
        return value
    }
    static func matches(_ app:NSRunningApplication,_ name:String) -> Bool {
        guard let bundle=app.bundleURL?.resolvingSymlinksInPath(),
              bundle.path==parent.appendingPathComponent(name+".app").path,
              let version=Bundle(url:bundle)?.object(forInfoDictionaryKey:"CFBundleVersion") as? String
        else {return false}
        return version==Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String
    }
    static var conflicting:Bool {
        for (id,name) in [("io.github.inksuite.editor","InkTeX"),("io.github.inksuite.tutor","InkTutor")] {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier:id) where !app.isTerminated {
                if app.processIdentifier==getpid() {continue}
                if id==Bundle.main.bundleIdentifier || !matches(app,name) {return true}
            }
        }
        if registration != nil {
            for id in ["local.inktex.homework","local.math.inktutor"] {
                if NSRunningApplication.runningApplications(withBundleIdentifier:id).contains(where:{!$0.isTerminated}) {return true}
            }
        }
        return false
    }
    static func start() {
        do {
            registration=try read(config,home:home,install:parent)
            guard !conflicting,valid(library,directory:true,optional:true),
                  ["draft.json","scratch.json","scratch.pid","scratch.ready","scratch.stroke"].allSatisfy({
                      valid(library.appendingPathComponent($0),optional:true)
                  }) else {throw CocoaError(.fileWriteFileExists)}
        } catch {
            let a=NSAlert()
            a.messageText="未打开这套 InkSuite"
            a.informativeText="发现另一套应用、路径冲突或本机接入配置异常。请退出旧版，并从已安装的同一个文件夹启动三个应用。不会改写作业或切换服务。"
            a.runModal()
            exit(1)
        }
        _=NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didLaunchApplicationNotification,object:nil,queue:.main) {_ in
            if conflicting {blocked=true}
        }
    }
}
