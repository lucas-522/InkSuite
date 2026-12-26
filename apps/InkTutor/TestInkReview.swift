import AppKit

// Exercise the same rendering, merge window and on-disk queue as the floating panel.
@main
enum ReviewTest {
    static func main() throws {
        let viewport = CGSize(width:200, height:100)
        func capture(_ strokes: String) throws -> InkReview.Frame {
            let doc = #"{"view":{"x":0,"y":0,"k":1},"strokes":["# + strokes + "]}"
            return try InkReview.capture(from: Data(doc.utf8), size: viewport)
        }
        let inside = #"{"w":2,"p":[[10,12],[40,30]]}"#
        let outside = #"{"w":2,"p":[[400,1],[450,20]]}"#
        let frame = try capture(inside)
        let clipped = try capture(inside + "," + outside)
        precondition(frame.includesLatest && !clipped.includesLatest)
        precondition(frame.png == clipped.png)
        precondition(frame.matches(clipped, after: 0.49))
        precondition(!frame.matches(clipped, after: 0.5))
        precondition(!frame.matches(nil, after: 0.1))
        do {
            _ = try capture(outside)
            fatalError("Empty viewport was accepted")
        } catch InkReview.Failure.empty {}
        func saved(_ strokes:String) throws -> InkReview.Frame {
            let json = #"{"view":{"x":0,"y":0,"k":1},"viewport":{"width":200,"height":100},"strokes":["# + strokes + "]}"
            return try InkReview.captureSaved(from:Data(json.utf8))
        }
        let prior=InkReview.Draft.Stroke(p:[[10,12],[40,30]],w:2)
        let fresh = #"{"w":2,"p":[[90,34],[90,75]]}"#
        let together = #"{"view":{"x":0,"y":0,"k":1},"viewport":{"width":200,"height":100},"strokes":["# + inside + "," + fresh + "]}"
        let filtered=try InkReview.captureSaved(from:Data(together.utf8),excluding:[prior])
        let onlyNew=try saved(fresh)
        precondition(filtered.png==onlyNew.png && filtered.includesLatest)
        let below = #"{"w":2,"p":[[50,112],[60,139]]}"#
        let both = try saved(inside + "," + below)
        precondition(both.png == frame.png && !both.includesLatest)
        do {
            _ = try saved(#"{"w":2,"p":[[-10,80],[-10,110],[100,110]]}"#)
            fatalError("Empty bounding box false positive")
        } catch InkReview.Failure.empty {}
        do {
            _ = try InkReview.captureSaved(from:Data(#"{"view":{"x":0,"y":0,"k":1},"strokes":[]}"#.utf8))
            fatalError("A legacy file without measured viewport must not be sent")
        } catch InkReview.Failure.read {}
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        try InkReview.save(clipped, base: base, pressed: Date())
        try InkReview.save(frame, base: base, pressed: Date())
        let files = try FileManager.default.contentsOfDirectory(atPath: base.appendingPathComponent("reviews").path)
        precondition(files.filter { $0.hasSuffix(".png") }.count == 2)
        precondition(files.filter { $0.hasSuffix(".stamp") }.count == 1)
        print("InkReview OK")
    }
}
