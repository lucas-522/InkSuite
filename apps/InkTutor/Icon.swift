import AppKit

let folder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let amber = NSColor(srgbRed:1,green:0.74,blue:0.38,alpha:1)
let teal = NSGradient(starting:NSColor(srgbRed:0.06,green:0.47,blue:0.4,alpha:1),
                      ending:NSColor(srgbRed:0.04,green:0.22,blue:0.24,alpha:1))!
func draw(_ ctx:CGContext, pixels:Int) {
    let s = CGFloat(pixels)/1024
    ctx.scaleBy(x:s,y:s)
    let base=NSBezierPath(roundedRect:NSRect(x:80,y:80,width:864,height:864),xRadius:198,yRadius:198)
    teal.draw(in:base,angle:-71)
    ctx.translateBy(x:0,y:1024)
    ctx.scaleBy(x:1,y:-1)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setFillColor(amber.cgColor)
    let small = pixels<=32
    func move(_ x:CGFloat,_ y:CGFloat){ctx.move(to:CGPoint(x:x,y:y))}
    func to(_ x:CGFloat,_ y:CGFloat){ctx.addLine(to:CGPoint(x:x,y:y))}
    func bez(_ a:CGFloat,_ b:CGFloat,_ c:CGFloat,_ d:CGFloat,_ x:CGFloat,_ y:CGFloat){
        ctx.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:a,y:b),control2:CGPoint(x:c,y:d))
    }
    ctx.setLineWidth(small ? 65:54)
    move(589,253)
    bez(559,247,532,245,496,245)
    bez(338,245,220,336,220,481)
    bez(220,562,253,621,318,667)
    bez(315,707,304,746,282,784)
    bez(349,779,417,750,458,719)
    bez(480,723,498,724,522,724)
    bez(686,724,805,620,805,483)
    bez(805,457,801,435,794,411)
    ctx.strokePath()
    ctx.setLineWidth(small ? 76:65)
    move(374,484)
    bez(407,503,439,537,460,573)
    bez(489,520,553,437,635,387)
    ctx.strokePath()
    ctx.fillEllipse(in:CGRect(x:659,y:214,width:132,height:132))
}

func render(_ n:Int, _ name:String) throws {
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    let gfx=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current=gfx
    draw(gfx.cgContext,pixels:n)
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
}
// Each resolution gets its own vector rasterization for crisp edges.
for dim in [16,32,128,256,512] {
    for scale in [1,2] {
        let suffix=scale==2 ? "@2x" : ""
        try render(dim*scale,"icon_\(dim)x\(dim)\(suffix).png")
    }
}
