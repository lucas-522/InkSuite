import Foundation
import Security

@main
enum ProviderChecks {
    static func main() throws {
        precondition(TutorMode.subscription.offersGoogleBackup && TutorMode.api.offersGoogleBackup)
        for mode in TutorMode.allCases where mode != .api && mode != .subscription {
            precondition(!mode.offersGoogleBackup)
        }
        precondition(!TutorMode.agy.paired && TutorMode.agy.provider==nil && !TutorMode.agy.validKey("fake-value"))
        precondition(TutorMode.antigravity.paired && TutorMode.antigravity.rawValue=="antigravity")
        do {_=try TutorSettings.mcpConfig(resources:URL(fileURLWithPath:"/"),mode:.agy);fatalError("unexpected pairing")}
        catch {}
        let providers:[TutorMode]=[.api,.deepseek,.gemini]
        precondition(Set(providers.compactMap(\.provider)).count==3)
        precondition(Set(providers.map(\.modelPreference)).count==3)
        precondition(TutorMode.api.modelPreference=="model")
        precondition(TutorMode.api.provider=="OpenAI")
        for mode in providers {
            let vault=TutorKey(account:mode.provider!)
            precondition(vault.query[kSecAttrAccount as String] as? String == mode.provider)
            precondition(vault.query[kSecAttrSynchronizable as String] as? Bool == false)
        }
        for name in ["gpt-5.4-mini","deepseek-flash","gemini-helium","m:2.1_a"] {
            precondition(TutorMode.validModel(name))
        }
        for name in ["","/model","sk-example","SK-example","AIzaExample","AQ.example","ok\n",String(repeating:"a",count:121)] {
            precondition(!TutorMode.validModel(name))
        }
        precondition(!TutorMode.gemini.validKey("sk-example"))
        precondition(!TutorMode.api.validKey("AIzaExample"))
        precondition(!TutorMode.deepseek.validKey("sk-proj-example"))
        precondition(!TutorMode.desktop.validKey("examplekey"))
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? fm.removeItem(at:root)}
        for mode in [TutorMode.mcp,.antigravity] {
            let config=try TutorSettings.mcpConfig(resources:root,mode:mode)
            let data=try JSONSerialization.jsonObject(with:Data(config.utf8)) as! [String:[String:[String:Any]]]
            let server=data["mcpServers"]!["inksuite"]!
            precondition(Set(server.keys)==["command","args"])
            precondition(server["command"] as? String == root.appendingPathComponent("python/bin/python3.13").path)
            precondition(server["args"] as? [String] == ["-I","-B",root.appendingPathComponent("ink_mcp.py").path,mode.rawValue])
            precondition(!mode.hasPairing("../example",home:root))
        }
        let temp=root.appendingPathComponent("handoff")
        let image=Data([1,2,3])
        let p=try GeminiHandoff.prepare(text:"",png:image,at:temp)
        let t=try GeminiHandoff.prepare(text:"formula",png:nil,at:temp)
        let imageRead=try Data(contentsOf:p),question=try String(contentsOf:t,encoding:.utf8)
        precondition(imageRead==image && p.pathExtension=="png")
        precondition(question=="formula" && t.pathExtension=="txt")
        let attrs=try fm.attributesOfItem(atPath:p.path)
        precondition((attrs[.posixPermissions] as! NSNumber).intValue & 0o077 == 0)
        do { _=try GeminiHandoff.prepare(text:"invalid",png:image,at:temp);fatalError("mixed payload") }
        catch {}
        let unrelated=temp.appendingPathComponent("user.txt")
        try image.write(to:unrelated)
        GeminiHandoff.clean(before:.distantPast,at:temp)
        precondition(fm.fileExists(atPath:p.path))
        GeminiHandoff.clean(before:.distantFuture,at:temp)
        precondition(!fm.fileExists(atPath:p.path) && !fm.fileExists(atPath:t.path))
        precondition(fm.fileExists(atPath:unrelated.path))
        print("Provider separation, model validation, MCP configs and private Gemini handoff OK")
    }
}
