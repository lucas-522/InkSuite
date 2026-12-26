import AppKit

@main enum PanelChecks {
    static func main() throws {
        _=NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let fm=FileManager.default, home=Installation.home
        precondition(home.deletingLastPathComponent().path == fm.temporaryDirectory.resolvingSymlinksInPath().path)
        try fm.createDirectory(at:home,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:home)}
        let box=home.appendingPathComponent("example")
        try fm.createDirectory(at:box,withIntermediateDirectories:false)
        try fm.createDirectory(at:Installation.standard,withIntermediateDirectories:true)
        Installation.registration=LocalRegistration(schema:1,installation:home.path,library:"Demo",
            sessionRoot:home.path,switchRoot:box.path,profiles:[.init(key:"one",title:"A",folder:box.path)])
        let t=Tutor()
        t.panel.contentView=t.card
        t.setupControls()
        t.refresh()
        precondition(t.route.target==nil && TutorMode.selected == .agy)
        let local=RouteTarget.workspace("one")
        let steps:[RouteTarget?]=[nil,.standard,.standard,local,local,.standard,nil,nil,.standard,nil,local]
        for (step,target) in steps.enumerated() {
            let old=t.route
            precondition(t.route.choose(target))
            if old.target != target {t.resetRoute(old)}
            t.refresh()
            let active=target != nil
            precondition(t.ask.isEnabled==active && t.look.isEnabled==active,"Button state at step \(step)")
            precondition(!t.asking && t.scroll.isHidden)
            if target == .standard {precondition(t.online && t.count.stringValue=="AGY 直连 · 1/1")}
            t.ask.performClick(nil)
            precondition(t.asking==active && t.scroll.isHidden != active,"Question click at step \(step)")
            if active {
                precondition(!t.send.isHidden && t.send.isEnabled && t.edit.isEditable)
                t.edit.string="example"
                t.refresh()
                precondition(t.asking && t.edit.string=="example")
                t.ask.performClick(nil)
                precondition(!t.asking && t.scroll.isHidden && t.send.isHidden)
            }
        }
        Installation.blocked=true
        t.refresh()
        precondition(!t.ask.isEnabled && !t.look.isEnabled && !t.send.isEnabled)
        print("Question button, input and send controls passed \(steps.count) selection steps and blocked state.")
    }
}
