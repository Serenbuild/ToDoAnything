import AppKit
import CoreText

typealias R = NSRect
typealias P = NSPoint
func rgb(_ c: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(c >> 16) / 255, green: CGFloat((c >> 8) & 255) / 255,
            blue: CGFloat(c & 255) / 255, alpha: 1)
}
enum Skin: String, CaseIterable {
    case rose, parasol, monochrome, pine
    var title:String {
        switch self {
        case .rose: return tr("玫瑰轻语","Rose Whisper")
        case .parasol: return tr("晴光漫野","Fields of Light")
        case .monochrome: return tr("月下墨影","Moonlit Ink")
        case .pine: return tr("松林清泉","Pine Spring")
        }
    }
    var palette:Ink {
        switch self {
        case .rose:
            return Ink(bg:rgb(0xfff7fa),side:rgb(0xfffbfc),text:rgb(0x39252e),quiet:rgb(0x916d7d),
                rule:rgb(0xe8d4dd),accent:rgb(0xd1244f),tint:rgb(0xfff0f5),sun:rgb(0xbb8955),
                coral:rgb(0xc23e5a),hover:rgb(0xfff1f6),light:rgb(0xe16c94),success:rgb(0x21ae80),
                onAccent:.white,soft:rgb(0xf9dce7))
        case .parasol:
            return Ink(bg:rgb(0xf2f8f9),side:rgb(0xfefdf9),text:rgb(0x263039),quiet:rgb(0x4c5b66),
                rule:rgb(0xd6dee4),accent:rgb(0x35728e),tint:rgb(0xe5f3fa),sun:rgb(0x9d7618),
                coral:rgb(0xb7534b),hover:rgb(0xf2f9fd),light:rgb(0x7db9d2),success:rgb(0x4f5e39),
                onAccent:.white,soft:rgb(0xcde7f5))
        case .pine:
            return Ink(bg:rgb(0xffffff),side:rgb(0xf9fbfa),text:rgb(0x20332d),quiet:rgb(0x63756e),
                rule:rgb(0xe1ebe6),accent:rgb(0x16745c),tint:rgb(0xe5f5ee),sun:rgb(0xbd8d37),
                coral:rgb(0xba534c),hover:rgb(0xf1f8f5),light:rgb(0x79bca9),success:rgb(0x249f86),
                onAccent:.white,soft:rgb(0xc5e8dc))
        case .monochrome:
            return Ink(bg:rgb(0x09090b),side:rgb(0x18181b),text:rgb(0xfafafa),quiet:rgb(0xb0b0ba),
                rule:rgb(0x3f3f46),accent:rgb(0xfafafa),tint:rgb(0x27272a),sun:rgb(0xfbbf24),
                coral:rgb(0xfb7185),hover:rgb(0x27272a),light:rgb(0xd4d4d8),success:rgb(0x34d399),
                onAccent:rgb(0x18181b),soft:rgb(0x3f3f46))
        }
    }
}
struct Ink {
    let bg,side,text,quiet,rule,accent,tint,sun,coral,hover,light,success,onAccent,soft:NSColor
}
func box(_ r: R, _ color: NSColor, _ radius: CGFloat = 0, stroke: CGFloat = 0) {
    let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
    color.set()
    if stroke > 0 { path.lineWidth = stroke; path.stroke() } else { path.fill() }
}
func line(_ pts: [P], _ color: NSColor, _ width: CGFloat = 1.6) {
    let path = NSBezierPath()
    path.move(to: pts[0])
    for p in pts.dropFirst() { path.line(to:p) }
    color.setStroke()
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.stroke()
}
// The board uses a small, fixed type scale. Reuse fonts across visible rows.
private var fontCache: [Int: NSFont] = [:]
func boardFont(_ size:CGFloat,_ weight:NSFont.Weight)->NSFont {
    let style = weight == .bold ? 3 : weight == .semibold ? 2 : weight == .medium ? 1 : 0
    let key = Int(size)*4+style
    if let font=fontCache[key] {return font}
    let face = ["PingFangSC-Regular","PingFangSC-Medium","PingFangSC-Semibold","PingFangSC-Semibold"][style]
    let font=NSFont(name:face,size:size) ?? NSFont.systemFont(ofSize:size,weight:weight)
    fontCache[key]=font
    return font
}
func label(_ text:String, _ x:CGFloat, _ center:CGFloat, _ size:CGFloat, _ color:NSColor,
           _ weight:NSFont.Weight = .regular, _ width:CGFloat = 999, right:Bool = false) {
    guard width > 0, !text.isEmpty, let ctx = NSGraphicsContext.current?.cgContext else { return }
    let font = boardFont(size,weight)
    let attrs: [NSAttributedString.Key: Any] = [.font:font, .foregroundColor:color]
    let raw = CTLineCreateWithAttributedString(NSAttributedString(string:text, attributes:attrs))
    var item = raw
    var w = CGFloat(CTLineGetTypographicBounds(raw,nil,nil,nil))
    if w > width {
        let token = CTLineCreateWithAttributedString(NSAttributedString(string:"…", attributes:attrs))
        guard let clipped = CTLineCreateTruncatedLine(raw,Double(width),.end,token) else { return }
        item = clipped
        w = CGFloat(CTLineGetTypographicBounds(item,nil,nil,nil))
    }
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.translateBy(x:right ? x-w : x, y:round(center + (font.ascender + font.descender)/2))
    ctx.scaleBy(x:1,y:-1)
    ctx.textPosition = .zero
    CTLineDraw(item,ctx)
    ctx.restoreGState()
}
func glyph(_ kind:String, _ x:CGFloat, _ y:CGFloat, _ color:NSColor, solid:Bool = false) {
    func p(_ a:CGFloat,_ b:CGFloat)->P { P(x:x+a,y:y+b) }
    func ring(_ r:CGFloat, _ fill:Bool = false) {
        let path = NSBezierPath(ovalIn:R(x:x-r,y:y-r,width:r*2,height:r*2))
        color.set(); path.lineWidth = 1.5
        if fill {path.fill()} else {path.stroke()}
    }
    switch kind {
    case "pin":
        line([p(-5,-6),p(5,-6)],color)
        line([p(-3,-6),p(-3,0),p(-6,3),p(6,3),p(3,0),p(3,-6)],color)
        line([p(0,3),p(0,8)],color)
    case "trash":
        line([p(-7,-4),p(7,-4)],color)
        line([p(-2,-7),p(2,-7)],color)
        line([p(-5,-4),p(-4,7),p(4,7),p(5,-4)],color)
        for dx:CGFloat in [-1.5,1.5] {line([p(dx,-1),p(dx,4)],color,1.2)}
    case "edit":
        line([p(-6,6),p(-5,2),p(4,-7),p(7,-4),p(-2,5),p(-6,6)],color)
        line([p(2,6),p(7,6)],color)
    case "folder":
        line([p(-7,-5),p(-2,-5),p(0,-3),p(7,-3),p(7,6),p(-7,6),p(-7,-5)],color)
    case "undo":
        line([p(-2,-7),p(-7,-2),p(-2,3)],color)
        line([p(-7,-2),p(2,-2),p(6,1),p(6,6)],color)
    case "import","export":
        let dy:CGFloat=kind=="import" ? 1 : -1
        line([p(-7,2),p(-7,7),p(7,7),p(7,2)],color)
        line([p(0,-7),p(0,2)],color)
        line([p(-4,-2),p(0,-2+4*dy),p(4,-2)],color)
    case "settings":
        for (i,dy) in [CGFloat(-5),0,5].enumerated() {
            let dx:CGFloat = i==1 ? 3 : -3
            line([p(-7,dy),p(dx-2,dy)],color,1.4)
            line([p(dx+2,dy),p(7,dy)],color,1.4)
            box(R(x:x+dx-1.8,y:y+dy-1.8,width:3.6,height:3.6),color,1.8,stroke:1.3)
        }
    case "return":
        line([p(6,-5),p(6,1),p(-6,1)],color,1.7)
        line([p(-2,-3),p(-6,1),p(-2,5)],color,1.7)
    case "list": ring(4.7,true)
    case "play":
        let path=NSBezierPath()
        path.move(to:p(-3,-5));path.line(to:p(5,0));path.line(to:p(-3,5));path.close()
        color.setFill();path.fill()
    case "check":
        line([p(-5,0),p(-1,4),p(6,-4)],color,2)
    case "today":
        ring(4)
        for i in 0..<8 {
            let a = CGFloat(i) * .pi / 4
            line([p(7*cos(a),7*sin(a)),p(9*cos(a),9*sin(a))],color,1.4)
        }
    case "star":
        let path = NSBezierPath()
        for i in 0..<10 {
            let a = CGFloat(i) * .pi / 5 - .pi/2
            let r: CGFloat = i%2 == 0 ? 8.7 : 4.45
            let point = p(r*cos(a),r*sin(a))
            if i==0 {path.move(to:point)} else {path.line(to:point)}
        }
        path.close(); path.lineJoinStyle = .round; path.lineWidth = 1.35
        color.set(); if solid {path.fill()}; path.stroke()
    case "done","circle":
        ring(8,solid)
        if kind=="done" {line([p(-3.8,0),p(-1,3),p(4,-3)],solid ? .white : color,1.7)}
    case "all":
        for i:CGFloat in [-5,0,5] {
            line([p(-3,i),p(7,i)],color,1.6);line([p(-8,i),p(-7,i)],color,2.3)
        }
    case "search":
        ring(5.7);line([p(4,4),p(9,9)],color,1.8)
    case "plus":
        line([p(-6,0),p(6,0)],color);line([p(0,-6),p(0,6)],color)
    case "close":
        line([p(-4,-4),p(4,4)],color);line([p(4,-4),p(-4,4)],color)
    case "more":
        for dx:CGFloat in [-5,0,5] { box(R(x:x+dx-1.5,y:y-1.5,width:3,height:3),color,1.5) }
    case "sync":
        line([p(-7,2),p(-3,6),p(6,-4)],color,1.8)
        line([p(-7,-2),p(-3,-6),p(2,-6)],color,1.6)
    default: ring(3.6,true)
    }
}
