import AppKit
let dir=URL(fileURLWithPath:"build/AppIcon.iconset")
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
for pt in [16,32,128,256,512] {
    for k in 1...2 {
        let n=pt*k
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
        let ctx=NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(n)/100,y:CGFloat(n)/100)
        let tile=NSBezierPath(roundedRect:NSRect(x:9,y:9,width:82,height:82),xRadius:19,yRadius:19)
        NSGradient(starting:NSColor(srgbRed:0.02,green:0.37,blue:0.32,alpha:1),ending:NSColor(srgbRed:0.16,green:0.75,blue:0.56,alpha:1))!.draw(in:tile,angle:65)
        let path=NSBezierPath()
        path.move(to:.init(x:29,y:49));path.line(to:.init(x:44,y:34));path.line(to:.init(x:71,y:65))
        path.lineCapStyle = .round;path.lineJoinStyle = .round;path.lineWidth=9
        NSColor.white.setStroke();path.stroke()
        NSColor(srgbRed:0.86,green:0.99,blue:0.56,alpha:1).setFill()
        NSBezierPath(ovalIn:NSRect(x:26,y:61,width:10,height:10)).fill()
        NSGraphicsContext.restoreGraphicsState()
        let name="icon_\(pt)x\(pt)\(k==2 ? "@2x" : "").png"
        try rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(name))
    }
}
