import WebKit
import PDFKit

@main
enum TestPrint {
    static var composer: PrintComposer!
    static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let ui=URL(fileURLWithPath:CommandLine.arguments[1])
        let input=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2]))
        let out=URL(fileURLWithPath:CommandLine.arguments[3])
        func run(_ payload:Data, _ done:@escaping (Result<Data,Error>)->Void) {
            composer=PrintComposer()
            composer.render(payload:payload,ui:ui,completion:done)
        }
        DispatchQueue.main.async {
            run(input) { result in
                do {
                    let bytes=try result.get()
                    try bytes.write(to:out)
                    let pdf=PDFDocument(data:bytes)!
                    guard pdf.pageCount>0, pdf.string?.precomposedStringWithCompatibilityMapping.contains("平方函数")==true else {fatalError("Missing Chinese text")}
                    let bounds=pdf.page(at:0)!.bounds(for:.mediaBox)
                    precondition(abs(bounds.height-842)<1 && abs(bounds.width-595)<1)
                    let text=String(repeating:"数学分析 ABCD 1234 公式验证。\n",count:140)+"末页检查"
                    func job(_ block:[String:String]) -> Data {
                        try! JSONSerialization.data(withJSONObject:["doc":["meta":["title":"分页检查"],"questions":[["title":"Q1","blocks":[block]]]]])
                    }
                    run(job(["type":"text","text":text])) { chain in
                        do {
                            let multi=PDFDocument(data:try chain.get())!
                            precondition(multi.pageCount>=3)
                            precondition(multi.page(at:multi.pageCount-1)?.string?.precomposedStringWithCompatibilityMapping.contains("末页检查")==true)
                            precondition(multi.string!.components(separatedBy:"ABCD").count==141)
                            run(job(["type":"math","body":"\\unknownXYZ{123}"])) { rejected in
                                guard case .failure = rejected else {fatalError("Bad math accepted")}
                                print("PDF OK, Chinese, equations, figure, \(multi.pageCount) pages, invalid formula rejected")
                                exit(0)
                            }
                        } catch {print(error.localizedDescription);exit(1)}
                    }
                } catch {print(error.localizedDescription);exit(1)}
            }
        }
        app.run()
    }
}
