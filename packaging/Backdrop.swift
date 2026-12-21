import AppKit

// Finder lays out the actual folder and Applications link on top of this canvas.
// All coordinates below are in points in a 660 × 410 window.
func color(_ value: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(value >> 16 & 255) / 255,
            green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: alpha)
}

func draw(scale: Int, folder: URL) throws {
    let width = 660, height = 410
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale,
        pixelsHigh: height * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = ctx
    let g = ctx.cgContext
    g.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    func text(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat,
              weight: NSFont.Weight, ink: Int, center: Bool = true) {
        let line = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color(ink)])
        line.draw(at: NSPoint(x: x - (center ? line.size().width / 2 : 0),
                              y: 410 - y - line.size().height / 2))
    }

    let sheet = NSRect(x: 0, y: 0, width: 660, height: 410)
    NSGradient(starting: color(0xF6FCF9), ending: color(0xE4F4F0))!.draw(in: sheet, angle: -90)
    g.setFillColor(color(0x146155, 0.12).cgColor)
    for x in stride(from: 10, to: 660, by: 20) {
        for y in stride(from: 10, to: 330, by: 20) {
            if (x >= 76 && x <= 584 && y < 100) || (x >= 60 && x <= 600 && y > 236) { continue }
            g.fillEllipse(in: CGRect(x: CGFloat(x) - 0.8, y: CGFloat(410 - y) - 0.8,
                                     width: 1.6, height: 1.6))
        }
    }
    text("InkSuite", x: 330, y: 45, size: 32, weight: .bold, ink: 0x103D38)
    text("将整个 InkSuite 文件夹拖到右侧的「应用程序」", x: 330, y: 86,
         size: 16, weight: .medium, ink: 0x315B54)
    g.setStrokeColor(color(0x107566).cgColor)
    g.setLineWidth(5)
    g.setLineCap(.round)
    g.setLineJoin(.round)
    g.move(to: CGPoint(x: 283, y: 211))
    g.addLine(to: CGPoint(x: 380, y: 211))
    g.move(to: CGPoint(x: 361, y: 230))
    g.addLine(to: CGPoint(x: 380, y: 211))
    g.addLine(to: CGPoint(x: 361, y: 192))
    g.strokePath()
    g.setFillColor(color(0xF8AA46).cgColor)
    g.fillEllipse(in: CGRect(x: 262, y: 206, width: 10, height: 10))

    g.setFillColor(color(0x103C37).cgColor)
    g.fill(CGRect(x: 0, y: 0, width: 660, height: 81))
    for (idx, item) in [("InkTeX", "手写作业"), ("InkBoard", "大黑板"), ("InkTutor", "悬浮辅导")].enumerated() {
        let x = CGFloat(idx * 198 + 61)
        let icon = NSImage(contentsOfFile: "docs/icons/\(item.0).png")!
        icon.draw(in: NSRect(x: x, y: 14, width: 54, height: 54))
        text(item.0, x: x + 64, y: 360, size: 15, weight: .semibold, ink: 0xFFFFFF, center: false)
        text(item.1, x: x + 64, y: 381, size: 12, weight: .regular, ink: 0xABD9CE, center: false)
    }
    let name = scale == 1 ? "Install.png" : "Install@2x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
}
for scale in 1...2 {
    try draw(scale: scale, folder: URL(fileURLWithPath: CommandLine.arguments[1]))
}
