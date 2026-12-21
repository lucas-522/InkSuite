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
