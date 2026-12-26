import Foundation

@main
enum BridgeChecks {
    static func main() throws {
        let fm=FileManager.default
        let home=URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent(".build").appendingPathComponent(UUID().uuidString)
        let root=home.appendingPathComponent("local"), a=root.appendingPathComponent("box")
        let b=home.appendingPathComponent("second"),install=home.appendingPathComponent("install")
        defer {try? fm.removeItem(at:home)}
        for d in [a,b,install] {try fm.createDirectory(at:d,withIntermediateDirectories:true)}
        let config=LocalRegistration(schema:1,installation:install.path,library:"Notes",
            sessionRoot:root.path,switchRoot:b.path,profiles:[
                .init(key:"one",title:"First",folder:a.path),
                .init(key:"two",title:"Second",folder:b.path)])
        let file=home.appendingPathComponent("registration.json")
        try JSONEncoder().encode(config).write(to:file)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:file.path)
        let decoded=try Installation.read(file,home:home,install:install)
        precondition(decoded==config)
        try fm.setAttributes([.posixPermissions:0o644],ofItemAtPath:file.path)
        do {_=try Installation.read(file,home:home,install:install);fatalError("permissions")} catch {}
        let bridge=LocalBridge(config)
        var routes=RouteGuard(keys:config.keys)
        precondition(routes.sync(bridge.snapshot().0) && routes.choose(.workspace("one")))
        let epoch=routes.epoch
        try bridge.write(routes,at:epoch){ folder in
            try LocalBridge.post("synthetic",lesson:Lesson(title:"Example"),to:folder)
        }
        let names=try fm.contentsOfDirectory(atPath:a.appendingPathComponent("questions").path)
        precondition(names.count==2 && names.contains{$0.hasSuffix(".context")})
        precondition(!fm.fileExists(atPath:b.appendingPathComponent("questions").path))
        let owner=root.appendingPathComponent("session.json")
        let g=String(repeating:"f",count:32)
        try JSONSerialization.data(withJSONObject:["schema":1,"owner":"two","generation":g,"automatic":false]).write(to:owner)
        precondition(bridge.snapshot().0 == .unavailable)
        try Data().write(to:b.appendingPathComponent("pulse"))
        do {try bridge.write(routes,at:epoch){_ in fatalError("cross-route submission")};fatalError()} catch {}
        precondition(routes.sync(bridge.snapshot().0))
        precondition(routes.target == .workspace("two") && !bridge.snapshot().1)
        do {_=try bridge.authorize(routes,at:routes.epoch,network:true);fatalError("network lease")} catch {}
        try Data().write(to:a.appendingPathComponent("pulse"))
        precondition(bridge.snapshot().0 == .unavailable)
        try fm.removeItem(at:a.appendingPathComponent("pulse"))
        try fm.createSymbolicLink(at:b.appendingPathComponent("reviews"),withDestinationURL:a)
        precondition(bridge.snapshot().0 == .unavailable)
        print("Bridge permissions, isolation, handoff, stale writes, network exclusion and redirected paths OK")
    }
}
