import AppKit
import CoreText

extension Board {
    func navRect(_ i:Int) -> R { R(x:12,y:62+CGFloat(i)*36,width:side-24,height:33) }
    func folderRect(_ i:Int) -> R {R(x:12,y:247+CGFloat(i)*33,width:side-24,height:31)}
    func rowRect(_ i:Int) -> R {R(x:side+19,y:91+CGFloat(i)*50,width:w-side-38,height:49)}
    func nav(_ r:R,_ name:String,_ icon:String,_ tint:NSColor,_ n:Int,_ active:Bool,_ c:Ink) {
        if active || r.contains(hover) {box(r,active ? c.tint : c.rule,8)}
        glyph(icon,r.minX+19,r.midY,active ? c.green : tint)
        label(name,r.minX+37,r.midY,13,active ? c.green : c.text,active ? .semibold : .regular,r.width-70)
        if n>0 {label(String(n),r.maxX-10,r.midY,11,active ? c.green : c.quiet,.medium,30,right:true)}
    }
    func paint() {
        let c=ink
        box(bounds,c.bg)
        box(R(x:0,y:0,width:side,height:h),c.side)
        box(R(x:side-1,y:0,width:1,height:h),c.rule)
        for i in 0..<4 {nav(navRect(i),names[i],scopes[i],[c.green,c.coral,c.sun,c.quiet][i],counts[i],scope==scopes[i],c)}
        label("我的清单",25,228,11,c.quiet,.semibold)
        glyph("plus",side-29,228,c.quiet)
        let palette=[0x4b9a96,0x8094d0,0xe4936a,0xb48dcc,0x9bad73]
        for (i,f) in lists.prefix(folderRows).enumerated() {
            let name=f.str("name")
            nav(folderRect(i),name,"list",rgb(palette[(i+listOffset)%palette.count]),f.num("count"),scope=="list" && list==name,c)
        }
        if lists.isEmpty {label("＋  新建清单",25,265,12,c.quiet)}
        if lists.count>folderRows || listOffset>0 {
            label("‹   \(listOffset+1)–\(listOffset+min(lists.count,folderRows))   ›",32,h-53,11,c.quiet)
        }
        glyph(mirror.folder==nil ? "dot" : "sync",27,h-26,mirror.lastError.isEmpty ? c.green : c.coral)
        label(mirror.status,43,h-26,12,c.quiet,.medium,106)
        glyph("more",side-29,h-26,c.quiet)
        if mode=="edit" { drawEditor(c);return }
        let x=side+31
        let date=day()
        if mode=="find" {
            box(R(x:x-3,y:29,width:w-x-30,height:39),c.side,10)
            glyph("search",x+15,47,c.green);glyph("close",w-53,48,c.quiet)
        } else {
            label(heading,x,43,24,c.text,.bold,w-x-110)
            let weekday = ["日","一","二","三","四","五","六"][Calendar.current.component(.weekday,from:Date())-1]
            let caption=scope=="today" ? "含逾期  ·  \(count) 项" : "\(count) 项"
            label("\(date.dropFirst(5).replacingOccurrences(of:"-",with:" / "))  周\(weekday)    ·    \(caption)",x+1,71,12,c.quiet,.medium)
            glyph("search",w-77,46,c.quiet)
            glyph("more",w-36,47,c.quiet)
        }
        if count==0 {
            let mid=(w+side)/2, y=(h+10)/2
            box(R(x:mid-25,y:y-58,width:50,height:50),c.tint,25)
            if mode=="find" {glyph("search",mid,y-34,c.green)}
            else {line([P(x:mid-10,y:y-34),P(x:mid-3,y:y-27),P(x:mid+11,y:y-41)],c.green,3)}
            let empty = ["all":"留一点空白给自己","today":"今天的事都完成了","star":"还没有标星的任务","done":"完成的任务会留在这里","list":"清单还是空的"]
            centered(mode=="find" ? "没有匹配的任务" : empty[scope]!,mid,y+18,15,c.text,.semibold)
            centered(mode=="find" ? "试试其他关键词" : (scope=="star" ? "点一下任务右侧的星标" : "按 ⌘ N 添加任务"),mid,y+44,12,c.quiet,.regular)
        }
        let tomorrow=day(1)
        for (i,t) in tasks.prefix(rows).enumerated() {
            let r=rowRect(i), y=r.midY, done=t.flag("done"), due=t.str("due")
            if selected==i || r.contains(hover) {box(r,selected==i ? c.tint : c.hover,9)}
            else if i>0 {box(R(x:r.minX+41,y:r.minY,width:r.width-54,height:0.7),c.rule)}
            glyph(done ? "done":"circle",r.minX+19,y,done ? rgb(0x269c7b) : c.quiet,solid:done)
            var meta = [String]()
            if !t.str("list").isEmpty && scope != "list" {meta.append(t.str("list"))}
            if !t.str("note").isEmpty {meta.append(t.str("note").replacingOccurrences(of:"\n",with:" "))}
            let width = r.width-(due.isEmpty ? 86:166)
            label(t.str("title"),r.minX+41,y-(meta.isEmpty ? 0:8),14,done ? c.quiet : c.text,.medium,width)
            label(meta.joined(separator:"  ·  "),r.minX+41,y+11,11,c.quiet,.regular,width)
            if !due.isEmpty {
                let short = due==date ? "今天" : due==tomorrow ? "明天" : due.prefix(4)==date.prefix(4) ? String(due.suffix(5)) : due
                label(short,r.maxX-45,y,11,done ? c.quiet : due<date ? c.coral : due==date ? c.green : c.quiet,.medium,76,right:true)
            }
            glyph("star",r.maxX-19,y,t.flag("star") ? c.sun : c.quiet.withAlphaComponent(0.55),solid:t.flag("star"))
        }
        if count>rows {
            let span=CGFloat(rows)*50
            box(R(x:w-6,y:91+span*CGFloat(offset)/CGFloat(count),width:3,height:span*CGFloat(rows)/CGFloat(count)),c.rule,1.5)
        }
        let bar=R(x:x-6,y:h-61,width:w-x-20,height:42)
        box(bar,c.side,11)
        if mode=="quick" || mode=="folder" {box(bar,c.green,11,stroke:1)}
        glyph("plus",x+13,bar.midY,c.green)
        if mode != "quick" && mode != "folder" {
            label("添加任务",x+35,bar.midY,14,c.green,.medium)
            label("⌘ N",bar.maxX-18,bar.midY,12,c.quiet,.medium,48,right:true)
        } else {label("↵",bar.maxX-17,bar.midY,16,c.green,.medium,26,right:true)}
        if !message.isEmpty {label(message,x,h-12,11,c.coral,.medium,w-x-16)}
    }
    func centered(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight) {
        let raw=CTLineCreateWithAttributedString(NSAttributedString(string:s,attributes:[.font:boardFont(size,weight)]))
        let width=CGFloat(CTLineGetTypographicBounds(raw,nil,nil,nil))
        label(s,x-width/2,y,size,color,weight)
    }
}
