import Foundation

@main
enum StudyChecks {
    static func main() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:dir)}
        let usage=Activity(folder:dir)
        precondition(usage.reserve(automatic:true))
        usage.finish(automatic:true,elapsed:1,result:.success(.posted,correction:true,step:""))
        precondition(usage.wait>40 && usage.wait<=45)
        precondition(usage.reserve(automatic:false))
        precondition(usage.wait>55 && usage.wait<=60)
        usage.select(.economy,changedLesson:true)
        precondition(usage.remaining==7 && !usage.reserve(automatic:true))
        let again=Activity(folder:dir)
        precondition(again.remaining==7 && again.wait>470)
        again.select(.practice,changedLesson:false)
        precondition(again.remaining==29 && !again.reserve(automatic:true))

        let book=Notebook(folder:dir)
        let a=Lesson(title:"one"),b=Lesson(title:"two")
        try book.store([a,b])
        book.active=a.id
        for n in 1...8 {try book.append("step \(n)",question:"",lesson:a.id)}
        precondition(book.current?.steps == ["step 4","step 5","step 6","step 7","step 8"])
        book.active=b.id
        precondition(book.current?.steps==[])
        let reopened=Notebook(folder:dir)
        precondition(reopened.current==nil && reopened.lessons.count==2)
        try Data("broken".utf8).write(to:dir.appendingPathComponent("activity.json"))
        let broken=Activity(folder:dir)
        precondition(broken.blocked && !broken.reserve(automatic:true) && broken.reserve(automatic:false))
        print("Activity and lessons OK")
    }
}
