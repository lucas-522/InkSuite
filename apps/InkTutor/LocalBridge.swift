import Foundation
import Darwin

/// Profiles are private user configuration. Only an authenticated external adapter
/// can claim a session. The app can enqueue input, never start/stop a conversation.
struct LocalBridge {
    struct Owner:Decodable {
        let owner, generation:String
        let schema:Int
        let automatic:Bool
    }
    enum Problem:Error {case changed, unavailable}
    final class Lease {
        let fd:Int32
        init(_ path:String) throws {
            let f=open(path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
            guard f>=0 else {throw Problem.unavailable}
            guard flock(f,LOCK_SH|LOCK_NB)==0 else {close(f);throw Problem.changed}
            fd=f
        }
        deinit {close(fd)}
    }
    let config:LocalRegistration?
    init(_ value:LocalRegistration?=Installation.registration) {config=value}
    var enabled:Bool {config != nil}
    func profile(_ target:RouteTarget?) -> LocalRegistration.Profile? {
        if case let .workspace(key)=target {return config?.profiles.first{$0.key==key}}
        return nil
    }
    func folder(_ target:RouteTarget?) -> URL {
        if let item=profile(target) {return URL(fileURLWithPath:item.folder,isDirectory:true)}
        return Installation.standard.appendingPathComponent("Tutor",isDirectory:true)
    }
    func snapshot()->(RouteBinding,Bool) {
        guard !Installation.blocked else {return (.unavailable,false)}
        guard let c=config else {return (.idle,false)}
        let root=URL(fileURLWithPath:c.sessionRoot,isDirectory:true)
        let state=root.appendingPathComponent("session.json")
        guard Installation.valid(root,directory:true),Installation.valid(state,optional:true) else {return (.unavailable,false)}
        var pulses=[String]()
        for p in c.profiles {
            let base=URL(fileURLWithPath:p.folder,isDirectory:true)
            guard Installation.valid(base,directory:true),
                  ["notes.json","pulse","lessons.json","activity.json","candidate.json"].allSatisfy({
                      Installation.valid(base.appendingPathComponent($0),optional:true)
                  }),
                  ["questions","reviews","events"].allSatisfy({
                      Installation.valid(base.appendingPathComponent($0),directory:true,optional:true)
                  }) else {return (.unavailable,false)}
            if FileManager.default.fileExists(atPath:base.appendingPathComponent("pulse").path) {pulses.append(p.key)}
        }
        guard FileManager.default.fileExists(atPath:state.path) else {
            return (pulses.isEmpty ? .idle:.unavailable,false)
        }
        guard let data=try? Data(contentsOf:state), let item=try? JSONDecoder().decode(Owner.self,from:data),
              item.schema==1,pulses==[item.owner],item.generation.utf8.count==32,
              item.generation.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else {return (.unavailable,false)}
        return (.bound(item.owner,item.generation),item.automatic)
    }
    func authorize(_ route:RouteGuard,at epoch:UInt64,network:Bool=false) throws -> Lease? {
        guard let target=route.target,!network || target == .standard else {throw Problem.unavailable}
        let lease=try config.map{try Lease(network ? $0.sessionRoot:$0.switchRoot)}
        guard route.permits(target,at:epoch,observing:snapshot().0) else {throw Problem.changed}
        return lease
    }
    func write(_ route:RouteGuard,at epoch:UInt64,body:(URL)throws->Void) throws {
        let lease=try authorize(route,at:epoch)
        try withExtendedLifetime(lease) {try body(folder(route.target))}
    }
    static func context(_ lesson:Lesson?) throws -> Data? {
        guard let lesson else {return nil}
        return try JSONSerialization.data(withJSONObject:["id":lesson.id.uuidString,"lesson":lesson.payload])
    }
    static func post(_ text:String,lesson:Lesson?,to base:URL,at date:Date=Date()) throws {
        let dir=base.appendingPathComponent("questions")
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let id=String(Int(date.timeIntervalSince1970*1000))+"-"+String(UUID().uuidString.prefix(6))
        let sidecar=dir.appendingPathComponent(id+".context")
        try context(lesson)?.write(to:sidecar,options:.atomic)
        do {try text.write(to:dir.appendingPathComponent(id+".txt"),atomically:true,encoding:.utf8)}
        catch {if lesson != nil {try? FileManager.default.removeItem(at:sidecar)};throw error}
    }
    struct Candidate:Codable {
        let generation,session,source,id:String
        let time:Double
        let png:Data
        let context:Data?
    }
    struct Reply:Decodable {
        let id, status:String
        let automatic,correction:Bool
        let seconds:Double
        let lesson:UUID?
        let summary:String
        let question:String
    }
    static func withdraw(_ base:URL,generation:String) {
        let url=base.appendingPathComponent("candidate.json")
        guard Installation.valid(url),let data=try? Data(contentsOf:url),
              let f=try? JSONDecoder().decode(Candidate.self,from:data),f.generation==generation else {return}
        try? FileManager.default.removeItem(at:url)
    }
}
