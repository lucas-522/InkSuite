import AppKit
import CryptoKit

/// A request freezes the visible part of the saved scratch pad, never the desktop.
enum InkReview {
    static let doubleTap: TimeInterval = 0.5
    struct Frame {
        let png: Data
        let source: String
        let includesLatest: Bool
        func matches(_ prev: Frame?, after elapsed: TimeInterval) -> Bool {
            guard elapsed >= 0, elapsed < InkReview.doubleTap, let other=prev else {return false}
            return png==other.png
        }
    }
    struct Draft: Decodable {
        struct View: Decodable { let x, y, k: CGFloat }
        struct Stroke: Decodable, Hashable { let p: [[CGFloat]]; let w: CGFloat }
        struct Viewport: Decodable { let width, height: CGFloat }
        let viewport: Viewport?
        let view: View
        let strokes: [Stroke]
    }
    enum Failure: String, Error {
        case empty = "这块画布没有笔迹，请移到要看的位置"
        case read = "没读到草稿，等 InkTeX 保存后再试"
        case write = "保存请求失败，请重试"
        case closed = "请先打开 InkTeX 草稿本"
    }

    static func editor() throws -> (app:NSRunningApplication,session:String) {
        let marker=Installation.library.appendingPathComponent("scratch.pid")
        guard Installation.valid(marker),let value = try? String(contentsOf:marker, encoding:.utf8),
              let pid=value.split(separator:" ").first, value.contains(" "), let id = Int32(pid), let app = NSRunningApplication(processIdentifier:id),
              app.bundleIdentifier == "io.github.inksuite.editor", Installation.matches(app,"InkTeX"), !Installation.blocked, !app.isHidden, !app.isTerminated
        else { throw Failure.closed }
        return (app,value)
    }

    // Actual canvas size is measured by the same web view that saved the strokes.
    static func captureSaved(from data:Data,excluding prior:Set<Draft.Stroke> = []) throws -> Frame {
        guard let draft = try? JSONDecoder().decode(Draft.self, from:data),
              let rect = draft.viewport, rect.width >= 1, rect.height >= 1,
              rect.width <= 32768, rect.height <= 32768 else { throw Failure.read }
        let visible=prior.isEmpty ? draft : Draft(viewport:rect,view:draft.view,strokes:draft.strokes.filter{!prior.contains($0)})
        return try render(visible, data, CGSize(width:rect.width,height:rect.height))
    }

    static func capture(from data:Data, size:CGSize) throws -> Frame {
        guard let draft = try? JSONDecoder().decode(Draft.self, from:data) else { throw Failure.read }
        return try render(draft,data,size)
    }

    private static func render(_ draft:Draft,_ data:Data,_ size:CGSize) throws -> Frame {
        guard draft.view.k > 0, draft.view.k <= 8, size.width > 0, size.height > 0
            else { throw Failure.read }
        let v = draft.view
        let scale = min(2, 2048/size.width, 1540/size.height)
        let w = Int(ceil(size.width*scale)), h = Int(ceil(size.height*scale))
        guard let ctx = CGContext(data:nil, width:w, height:h, bitsPerComponent:8,
                bytesPerRow:0, space:CGColorSpaceCreateDeviceGray(),
                bitmapInfo:CGImageAlphaInfo.none.rawValue) else { throw Failure.write }
        ctx.setFillColor(gray:1,alpha:1)
        ctx.fill(CGRect(x:0,y:0,width:w,height:h))
        ctx.translateBy(x:0, y:CGFloat(h))
        ctx.scaleBy(x:scale, y:-scale)
        ctx.setStrokeColor(gray:0,alpha:1)
        ctx.setFillColor(gray:0,alpha:1)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let visible = CGRect(origin:.zero, size:size)
        ctx.clip(to:visible)
        var drew = false
        for stroke in draft.strokes where !stroke.p.isEmpty && stroke.w > 0 {
            let path = CGMutablePath()
            for (i, point) in stroke.p.enumerated() {
                guard point.count == 2 else { throw Failure.read }
                let p = CGPoint(x:point[0]*v.k+v.x, y:point[1]*v.k+v.y)
                if i == 0 { path.move(to:p) } else { path.addLine(to:p) }
            }
            let width = max(1.5/scale,stroke.w*v.k)
            let dot = path.boundingBoxOfPath.insetBy(dx:-width/2,dy:-width/2)
            guard visible.intersects(dot) else { continue }
            if stroke.p.count == 1 { ctx.fillEllipse(in:dot) }
            else { ctx.setLineWidth(width); ctx.addPath(path); ctx.strokePath() }
            drew = true
        }
        // A path's bounding box can overlap the viewport even when all ink is outside.
        guard drew, let pixels=ctx.data?.assumingMemoryBound(to:UInt8.self),
              (0..<h).contains(where:{row in
                UnsafeBufferPointer(start:pixels.advanced(by:row*ctx.bytesPerRow),count:w).contains{$0<250}
              }) else {throw Failure.empty}
        guard let img = ctx.makeImage(),
              let png = NSBitmapImageRep(cgImage:img).representation(using:.png,properties:[:])
            else { throw Failure.write }
        let last = draft.strokes.last?.p.last
        let includesLatest = last.map { pt in
            pt.count == 2 && visible.contains(CGPoint(x:pt[0]*v.k+v.x, y:pt[1]*v.k+v.y))
        } ?? false
        let source = SHA256.hash(data:data).map {String(format:"%02x",$0)}.joined()
        return Frame(png:png, source:source, includesLatest:includesLatest)
    }

    static func save(_ frame:Frame, base:URL, pressed:Date, context:Data?=nil) throws {
        let dir = base.appendingPathComponent("reviews", isDirectory:true)
        let id = "look-\(Int(pressed.timeIntervalSince1970*1000))-\(UUID().uuidString.prefix(8))"
        let marker = dir.appendingPathComponent(id+".stamp")
        do {
            try FileManager.default.createDirectory(at:dir, withIntermediateDirectories:true,
                                                    attributes:[.posixPermissions:0o700])
            // Publish the image last. A scrolled-back view must never mask new handwriting.
            if frame.includesLatest {
                try frame.source.write(to:marker, atomically:true, encoding:.utf8)
            }
            try context?.write(to:dir.appendingPathComponent(id+".context"),options:.atomic)
            try frame.png.write(to:dir.appendingPathComponent(id+".png"),options:.atomic)
        } catch {
            try? FileManager.default.removeItem(at:marker)
            if context != nil {try? FileManager.default.removeItem(at:dir.appendingPathComponent(id+".context"))}
            throw Failure.write
        }
    }
}
