import WebKit
import PDFKit

/// Render one A4 page at a time from a local-only document. Preserve selectable text.
final class PrintComposer: NSObject, WKNavigationDelegate {
    private let view = WKWebView(frame: NSRect(x:0,y:0,width:595,height:842))
    private let combined = PDFDocument()
    private var finishBlock: ((Result<Data,Error>) -> Void)?
    private var doc: [String:Any] = [:]

    private func failure(_ text: String) {
        finish(.failure(NSError(domain:"InkSuite.PDF",code:1,
            userInfo:[NSLocalizedDescriptionKey:text])))
    }
    private func finish(_ result: Result<Data,Error>) {
        guard let block = finishBlock else {return}
        finishBlock=nil
        view.navigationDelegate=nil
        block(result)
    }
    func render(payload: Data, ui: URL, completion: @escaping (Result<Data,Error>) -> Void) {
        finishBlock=completion
        guard let request = try? JSONSerialization.jsonObject(with:payload) as? [String:Any],
              let document=request["doc"] as? [String:Any] else {
            failure("作业数据无法读取");return
        }
        doc=document
        view.navigationDelegate=self
        view.loadFileURL(ui.appendingPathComponent("print.html"),allowingReadAccessTo:ui)
        DispatchQueue.main.asyncAfter(deadline:.now()+90) { [weak self] in
            self?.failure("排版超时，请分次导出")
        }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(.failure(error))
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(.failure(error))
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        failure("排版进程已停止，请重新导出")
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        view.callAsyncJavaScript("return await paginate(doc)", arguments:["doc":doc],in:nil,in:.page) { result in
            do {
                let info=try result.get() as? [String:Any]
                guard let count=info?["count"] as? Int, (1...300).contains(count) else {
                    self.failure(info?["error"] as? String ?? "分页失败");return
                }
                self.capture(index:0,count:count)
            } catch {self.finish(.failure(error))}
        }
    }
    private func capture(index:Int, count:Int) {
        guard finishBlock != nil else {return}
        let config=WKPDFConfiguration()
        config.rect=CGRect(x:0,y:index*842,width:595,height:842)
        view.createPDF(configuration:config) { result in
            do {
                guard let page=PDFDocument(data:try result.get())?.page(at:0) else {
                    self.failure("第 \(index+1) 页生成失败");return
                }
                self.combined.insert(page,at:index)
                if index+1<count {self.capture(index:index+1,count:count);return}
                guard let data=self.combined.dataRepresentation() else {
                    self.failure("无法保存 PDF");return
                }
                self.finish(.success(data))
            } catch {self.finish(.failure(error))}
        }
    }
}
