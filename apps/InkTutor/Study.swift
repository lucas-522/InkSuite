import AppKit

struct Lesson: Codable {
    var id = UUID()
    var title = ""
    var problem = ""
    var goal = ""
    var constraints = ""
    var style = "只给一个提示"
    var steps = [String]()

    var payload: [String:Any] {
        ["title":title, "题目":problem, "证明或计算目标":goal,
         "方法限制":constraints, "教学偏好":style, "近期推导摘要（可能有误）":steps]
    }
    var hasContent: Bool {
        ![title,problem,goal,constraints].joined().trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }
}

// No persistent active selection. Sending context requires an explicit choice after launch.
final class Notebook {
    private let file: URL
    var lessons = [Lesson]()
    var active: UUID?
    var current: Lesson? { lessons.first { $0.id == active } }
    var unavailable = false
    init(folder:URL) {
        file=folder.appendingPathComponent("lessons.json")
        if FileManager.default.fileExists(atPath:file.path) {
            do { lessons=try JSONDecoder().decode([Lesson].self,from:Data(contentsOf:file)) }
            catch { unavailable=true }
        }
    }
    func store(_ values:[Lesson]) throws {
        if unavailable { throw CocoaError(.fileReadCorruptFile) }
        try JSONEncoder().encode(values).write(to:file,options:.atomic)
        lessons=values
    }
    func append(_ note:String, question:String, lesson:UUID) throws {
        guard let i=lessons.firstIndex(where:{$0.id==lesson}) else {return}
        var list=lessons
        let prefix=question.isEmpty ? "" : "问 " + String(question.prefix(140)) + " · "
        let entry=prefix + String(note.prefix(320))
        guard !entry.isEmpty, list[i].steps.last != entry else {return}
        list[i].steps=Array((list[i].steps + [entry]).suffix(5))
        try store(list)
    }
}

final class StudyDialog: NSObject {
    var allowSave:(() throws -> AnyObject?)?
    private let book:Notebook
    private var list:[Lesson]
    private let select=NSPopUpButton(), style=NSPopUpButton(), mode=NSPopUpButton()
    private let name=NSTextField(), constraints=NSTextField(), goal=NSTextField()
    private let problem=NSTextView(), history=NSTextView()
    private let enabled=NSButton(checkboxWithTitle:"联网提问及查看时附上所选题目、偏好与近期摘要", target:nil, action:nil)
    private let error=NSTextField(wrappingLabelWithString:"")
    private var position:Int?
    private var fresh = Lesson()
    private let remove=NSButton(title:"删除本题",target:nil,action:nil)
    private let clear=NSButton(title:"清空进展",target:nil,action:nil)
    init(book:Notebook) {
        self.book=book
        list=book.lessons
        super.init()
    }

    private func capture() -> Lesson {
        var value=position.map {list[$0]} ?? fresh
        value.title=name.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        value.problem=problem.string
        value.goal=goal.stringValue
        value.constraints=constraints.stringValue
        value.style=style.titleOfSelectedItem ?? value.style
        return value
    }
    private func retainEdits(){
        let value=capture()
        if let i=position {list[i]=value} else {fresh=value}
    }
    private func reload(_ index:Int?){
        position=index
        select.removeAllItems()
        select.addItem(withTitle:"＋ 新题目")
        for (i,item) in list.enumerated() {
            select.addItem(withTitle:"\(i+1)  " + (item.title.isEmpty ? "未命名题目" : item.title))
        }
        select.selectItem(at:index.map{$0+1} ?? 0)
        let value=index.map{list[$0]} ?? fresh
        name.stringValue=value.title
        problem.string=value.problem
        problem.undoManager?.removeAllActions(withTarget:problem)
        goal.stringValue=value.goal
        constraints.stringValue=value.constraints
        style.selectItem(withTitle:value.style)
        history.string=value.steps.joined(separator:"\n\n")
        clear.isEnabled = !value.steps.isEmpty
        remove.isEnabled = index != nil
        error.stringValue=""
    }
    @objc private func change() {
        let i=select.indexOfSelectedItem-1
        retainEdits()
        reload(i>=0 ? i:nil)
        enabled.state = .off
    }
    @objc private func deleteLesson() {
        guard let i=position else {return}
        list.remove(at:i)
        enabled.state = .off
        reload(nil)
        error.stringValue="保存后删除本题及摘要。取消可撤销。"
    }
    @objc private func clearSteps() {
        guard let i=position else {return}
        retainEdits()
        list[i].steps=[]
        reload(i)
    }
    func show(selected:FeedbackPolicy.Mode,stats:String,online:Bool,localChat:Bool=false)->FeedbackPolicy.Mode? {
        let alert=NSAlert()
        alert.messageText="辅导设置与当前题目"
        alert.window.level = .modalPanel
        alert.addButton(withTitle:"保存")
        alert.addButton(withTitle:"取消")
        let box=NSView(frame:NSRect(x:0,y:0,width:480,height:458))
        func add(_ v:NSView,_ x:Int,_ y:Int,_ w:Int,_ h:Int=24) {
            v.frame=NSRect(x:x,y:y,width:w,height:h)
            box.addSubview(v)
        }
        func label(_ s:String,_ y:Int){
            add(NSTextField(labelWithString:s),0,y,68,20)
        }
        func area(_ v:NSTextView,_ y:Int,_ h:Int) {
            let scroll=NSScrollView()
            scroll.borderType = .bezelBorder
            scroll.hasVerticalScroller=true
            v.isRichText=false
            v.font = .systemFont(ofSize:13)
            v.allowsUndo=true
            v.isVerticallyResizable=true
            v.isHorizontallyResizable=false
            v.autoresizingMask=[.width]
            v.textContainerInset=NSSize(width:3,height:3)
            v.frame=NSRect(x:0,y:0,width:380,height:h)
            v.textContainer?.widthTracksTextView=true
            scroll.documentView=v
            add(scroll,72,y,408,h)
        }
        label("自动点评",433)
        for option in FeedbackPolicy.Mode.allCases {mode.addItem(withTitle:option.summary)}
        mode.selectItem(at:FeedbackPolicy.Mode.allCases.firstIndex(of:selected) ?? 0)
        add(mode,69,432,412,26)
        let report=NSTextField(wrappingLabelWithString:stats)
        report.font = .systemFont(ofSize:12)
        report.textColor = .secondaryLabelColor
        add(report,0,392,480,36)
        label("本机题库",361)
        select.target=self
        select.action=#selector(change)
        add(select,69,359,303,26)
        remove.target=self
        remove.action=#selector(deleteLesson)
        add(remove,379,359,101,26)
        label("简称",331)
        name.placeholderString="例如  一致连续性 · 第 3 题"
        add(name,72,329,408)
        label("题干",298)
        area(problem,253,69)
        label("目标",224)
        goal.placeholderString="这一步想证明什么"
        add(goal,72,222,408)
        label("方法限制",194)
        constraints.placeholderString="例如  不用导数或洛必达法则"
        add(constraints,72,192,408)
        label("教学偏好",164)
        style.addItems(withTitles:["只给一个提示","先提问，等我尝试","检查每一步的严谨性","先讲直观，再给证明","需要时给完整解答"])
        add(style,69,162,412,26)
        label("近期进展",133)
        history.isEditable=false
        area(history,83,72)
        clear.target=self
        clear.action=#selector(clearSteps)
        add(clear,373,53,107,26)
        enabled.state=book.active == nil ? .off:.on
        if localChat {enabled.title="将本题、偏好与摘要附给当前对话"}
        enabled.isEnabled=(online || localChat) && !book.unavailable
        add(enabled,0,53,374,26)
        let hint=NSTextField(wrappingLabelWithString:localChat ? "只发给所选对话。切换或重启后需重新勾选。自动观察由原对话开启。" : online ?
            "题目保存在本机。启用后保留最近 5 条摘要，换题或重启后需重新勾选。" :
            "当前模式只整理题目。切换到 API、订阅或已配对的助手可附题。")
        hint.font = .systemFont(ofSize:11.5)
        hint.textColor = .secondaryLabelColor
        add(hint,0,27,480,24)
        error.textColor = .systemRed
        error.font = .systemFont(ofSize:12)
        add(error,0,0,480,26)
        reload(list.firstIndex(where:{$0.id==book.active}))
        if book.unavailable {
            error.stringValue="题库无法读取，已保护原文件。仍可切换自动模式。"
            for v in [select,name,goal,constraints,style] as [NSControl] {v.isEnabled=false}
            problem.isEditable=false
        }
        alert.accessoryView=box
        NSApp.activate(ignoringOtherApps:true)
        while alert.runModal() == .alertFirstButtonReturn {
            let selectedMode=FeedbackPolicy.Mode.allCases[mode.indexOfSelectedItem]
            if book.unavailable {return selectedMode}
            retainEdits()
            var saved=list
            var choice=position
            if fresh.hasContent {
                if position==nil {choice=saved.count}
                saved.append(fresh)
            }
            if enabled.state == .on && choice==nil {
                error.stringValue="请填写题目或取消附带上下文。"
                continue
            }
            if let invalid=saved.firstIndex(where:{$0.title.isEmpty || $0.title.utf16.count>60 || $0.problem.utf16.count>3000 || $0.goal.utf16.count>300 || $0.constraints.utf16.count>300}) {
                if invalid != choice {
                    reload(invalid<list.count ? invalid:nil)
                    enabled.state = .off
                }
                error.stringValue="每题需填写简称（最多 60 字），题干最多 3000 字，目标、限制各 300 字。"
                continue
            }
            if saved.count>100 { error.stringValue="最多保存 100 道题，请先删除旧题。";continue }
            do {
                let lease=try allowSave?()
                try withExtendedLifetime(lease) {try book.store(saved)}
            } catch {
                self.error.stringValue="无法保存题库，原文件已保留。"
                continue
            }
            book.active = enabled.state == .on && (online || localChat) ? choice.map{saved[$0].id}:nil
            return selectedMode
        }
        return nil
    }
}
