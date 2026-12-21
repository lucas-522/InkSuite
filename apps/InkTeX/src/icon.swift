import AppKit
let path=CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath:path,withIntermediateDirectories:true)
for dim in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=dim*scale
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
        let g=NSGraphicsContext.current!.cgContext
        g.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let rect=NSRect(x:80,y:80,width:864,height:864)
        let base=NSBezierPath(roundedRect:rect,xRadius:198,yRadius:198)
        NSGradient(starting:NSColor(srgbRed:0.06,green:0.47,blue:0.4,alpha:1),ending:NSColor(srgbRed:0.04,green:0.22,blue:0.24,alpha:1))!.draw(in:base,angle:-71)
        g.translateBy(x:54,y:970);g.scaleBy(x:25.4,y:-25.4)
        if CommandLine.arguments.contains("--board") {
            g.setLineWidth(1.9);g.setStrokeColor(NSColor.white.cgColor);g.setLineCap(.round)
            g.addPath(CGPath(roundedRect:CGRect(x:6.5,y:8.5,width:23,height:17),cornerWidth:2.5,cornerHeight:2.5,transform:nil))
            g.move(to:CGPoint(x:12,y:29));g.addLine(to:CGPoint(x:24,y:29));g.strokePath()
            g.move(to:CGPoint(x:10.5,y:20))
            g.addCurve(to:CGPoint(x:24.7,y:14),control1:CGPoint(x:15,y:8),control2:CGPoint(x:18,y:26))
            g.strokePath()
            g.setFillColor(NSColor(srgbRed:1,green:0.74,blue:0.38,alpha:1).cgColor)
            g.fillEllipse(in:CGRect(x:22.6,y:11.9,width:4.2,height:4.2))
        } else {
            g.setLineWidth(2.4);g.setStrokeColor(NSColor.white.cgColor);g.setLineCap(.round)
            g.move(to:CGPoint(x:7,y:25));g.addCurve(to:CGPoint(x:21,y:8),control1:CGPoint(x:16,y:26),control2:CGPoint(x:15,y:9))
            g.addCurve(to:CGPoint(x:21,y:25),control1:CGPoint(x:27,y:7),control2:CGPoint(x:11,y:30))
            g.addLine(to:CGPoint(x:29,y:19));g.move(to:CGPoint(x:10,y:16));g.addLine(to:CGPoint(x:25,y:16));g.strokePath()
            g.setFillColor(NSColor(srgbRed:1,green:0.74,blue:0.38,alpha:1).cgColor);g.fillEllipse(in:CGRect(x:24.8,y:7.8,width:4.4,height:4.4))
        }
        let file=path+"/icon_\(dim)x\(dim)"+(scale==2 ? "@2x":"")+".png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
    }
}
