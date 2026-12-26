import Foundation

extension FeedbackPolicy.Mode {
    var summary: String {
        switch self {
        case .economy: return "节省 · 停笔 10 秒 · 间隔 8 分钟 · 每小时 8 次"
        case .balanced: return "均衡 · 停笔 8 秒 · 自适应间隔 · 每小时 15 次"
        case .practice: return "陪练 · 停笔 5 秒 · 间隔 1 分钟 · 每小时 30 次"
        }
    }
}

/// No prompt, image, answer or account identifier is stored here.
struct DailyCounts: Codable {
    var date=Calendar.current.startOfDay(for:Date())
    var automatic=0, manual=0, quiet=0, duplicate=0, corrections=0, failures=0, finished=0
    var seconds=0.0
    var accepted=0, dismissed=0
    var report:String {
        let interval=finished>0 ? String(format:"%.1f 秒",seconds/Double(finished)):"—"
        let rate=automatic>0 ? "\(Int(Double(quiet)*100/Double(automatic)))%":"—"
        return "今日尝试  自动 \(automatic)　手动 \(manual)　静默 \(rate)　纠错 \(corrections)　失败 \(failures)\n平均 \(interval)　重复 \(duplicate)　采纳 \(accepted)　忽略 \(dismissed)　·  次数不代表额度"
    }
}

final class Activity {
    struct Record:Codable {
        var mode="balanced"
        var times=[Double]()
        var manual:Double?
        var daily=DailyCounts()
        var results=[String]()
        var receipts:[String]?
    }
    private let file:URL
    private var record=Record()
    private(set) var policy=FeedbackPolicy(mode:.balanced)
    private(set) var blocked=false
    private var now:Double {Date().timeIntervalSince1970}
    var remaining:Int {policy.remaining(at:now)}
    var wait:Double {policy.wait(at:now)}
    var report:String {rollover();return blocked ? "用量记录不可读或写入失败。自动辅导已暂停，仍可手动提问。":record.daily.report}
    init(folder:URL) {
        file=folder.appendingPathComponent("activity.json")
        if FileManager.default.fileExists(atPath:file.path) {
            do { record=try JSONDecoder().decode(Record.self,from:Data(contentsOf:file)) }
            catch { blocked=true;return }
        }
        policy=FeedbackPolicy(mode:FeedbackPolicy.Mode(rawValue:record.mode) ?? .balanced,history:record.times)
        if let t=record.manual {policy.manual(at:t)}
        if let last=record.times.last, now-last<3600 {
            for result in record.results.suffix(3) {
                policy.finish(result=="quiet" ? .quiet : result=="correction" ? .correction:.other)
            }
        }
    }
    private func rollover() {
        if !Calendar.current.isDateInToday(record.daily.date) {record.daily=DailyCounts()}
    }
    @discardableResult private func save()->Bool {
        guard !blocked else {return false}
        do {
            try JSONEncoder().encode(record).write(to:file,options:.atomic)
            return true
        } catch {blocked=true;return false}
    }
    func select(_ mode:FeedbackPolicy.Mode, changedLesson:Bool) {
        guard mode != policy.mode || changedLesson else {return}
        record.mode=mode.rawValue
        record.results=[]
        policy=FeedbackPolicy(mode:mode,history:record.times)
        if let t=record.manual {policy.manual(at:t)}
        save()
    }
    // Reserve before dispatch. Errors still count because delivery is not always observable.
    func reserve(automatic:Bool)->Bool {
        rollover()
        let t=now
        if automatic {
            guard !blocked, policy.recordAuto(at:t) else {return false}
            record.times=policy.history
            record.daily.automatic+=1
        } else {
            record.manual=max(record.manual ?? t,t)
            policy.manual(at:t)
            record.daily.manual+=1
        }
        return save() || !automatic
    }
    func processed(_ id:String)->Bool {record.receipts?.contains(id) == true}
    func finish(automatic:Bool, elapsed:Double, result:TutorRequest.Outcome,receipt:String?=nil) {
        if let receipt {record.receipts=Array(((record.receipts ?? [])+[receipt]).suffix(80))}
        rollover()
        record.daily.finished+=1
        record.daily.seconds+=max(0,elapsed)
        var status="other"
        switch result {
        case .failed:record.daily.failures+=1
        case .success(let outcome,let correction,_):
            if outcome == .quiet {record.daily.quiet+=1;status="quiet"}
            if outcome == .duplicate {record.daily.duplicate+=1}
            if correction {record.daily.corrections+=1;status="correction"}
        }
        if automatic {
            record.results=Array((record.results+[status]).suffix(3))
            policy.finish(status=="quiet" ? .quiet : status=="correction" ? .correction:.other)
        }
        save()
    }
    func vote(accepted:Bool) {
        rollover()
        if accepted {record.daily.accepted+=1} else {record.daily.dismissed+=1}
        save()
    }
}
