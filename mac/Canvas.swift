import AppKit
import CoreText

extension Board {
    var taskTop:CGFloat {mode=="quick" ? 126:186}
    var entryRect:R {R(x:side+30,y:mode=="quick" ? h-70:126,width:w-side-60,height:45)}
    var targetRect:R {R(x:w-169,y:entryRect.midY-14,width:92,height:28)}
    func navRect(_ i:Int) -> R {R(x:13,y:110+CGFloat(i)*36,width:side-26,height:34)}
    func folderRect(_ i:Int) -> R {R(x:13,y:293+CGFloat(i)*33,width:side-26,height:31)}
    func rowRect(_ i:Int) -> R {R(x:side+30,y:taskTop+CGFloat(i)*56,width:w-side-60,height:56)}
    func nav(_ r:R,_ name:String,_ icon:String,_ tint:NSColor,_ n:Int,_ chosen:Bool,_ c:Ink) {
        let active=chosen && !settingsOpen
        if active || (!settingsOpen && r.contains(hover)) {box(r,active ? c.tint : c.hover,9)}
        glyph(icon,r.minX+19,r.midY,active && icon != "list" ? c.accent : tint)
        if icon=="list" && !settingsOpen && r.contains(hover) && colorList==nil {
            box(R(x:r.minX+11.5,y:r.midY-7.5,width:15,height:15),tint,7.5,stroke:1)
        }
        label(icon=="list" ? displayName(name):name,r.minX+38,r.midY,13,active ? c.accent : c.quiet,.semibold,r.width-72)
        if n>0 {label(String(n),r.maxX-13,r.midY,11,active ? c.accent : c.quiet,.medium,33,right:true)}
    }
    func sidebar(_ c:Ink) {
        box(R(x:0,y:0,width:side,height:h),c.side)
        box(R(x:side-1,y:0,width:1,height:h),c.rule)
        box(R(x:23,y:37,width:32,height:32),c.accent,10)
        line([P(x:31,y:53),P(x:37,y:59),P(x:47,y:48)],c.onAccent,3)
        box(R(x:30,y:45,width:4,height:4),c.onAccent,2)
        label("todo",64,53,16,c.text,.bold)
        label("anything",64+measure("todo",16,.bold),53,16,c.accent,.bold)
        label(tr("工作区","Workspace"),27,94,11,c.quiet,.semibold)
        for i in scopes.indices {nav(navRect(i),names[i],scopes[i],c.quiet,counts[i],scope==scopes[i],c)}
        label(tr("我的清单","My Lists"),27,275,11,c.quiet,.semibold)
        glyph("plus",side-32,275,c.accent)
        for (i,f) in sidebarLists.enumerated() {
            let name=f.str("name")
            nav(folderRect(i),name,"list",tag(name).color,f.num("count"),scope=="list" && list==name,c)
        }
        if lists.count>folderRows || listOffset>0 {
            centered("‹       \(listOffset+1)–\(listOffset+min(lists.count,folderRows))       ›",side/2,h-75,11,c.quiet,.medium)
        }
        box(R(x:22,y:h-63,width:side-44,height:1),c.rule)
        if settingsOpen || settingsRect.contains(hover) {box(settingsRect,c.tint,9)}
        glyph("settings",32,h-35,settingsOpen ? c.accent:c.quiet)
        label(tr("设置","Settings"),51,h-35,13,settingsOpen ? c.accent:c.text,.semibold)
        label("⌘ ,",side-27,h-35,12,c.quiet,.medium,40,right:true)
        paintColors(c)
    }
    func pageTitle(_ text:String,_ x:CGFloat,_ y:CGFloat,_ c:Ink) {
        let width=w-x-(language == .english && !settingsOpen ? 262:168)
        let size:CGFloat=26
        label(text,x,y,size,c.text,.bold,width)
        let end=measure(text,size,.bold)
        if end<width {label(".",x+end+1,y,size,c.accent,.bold)}
    }
    func topbar(_ c:Ink) {
        let x=side+30
        let crumb=settingsOpen ? tr("偏好","Preferences"):tr("工作区","Workspace")
        let lead=max(36,measure(crumb,12,.medium))
        label(crumb,x,40,12,c.quiet,.medium)
        label("›",x+lead+12,40,16,c.quiet)
        label(importing != nil ? "Microsoft To Do" : updateOpen ? tr("应用更新","App Updates") : (settingsOpen ? tr("设置","Settings"):heading),x+lead+30,40,12,c.text,.medium,w-x-274-lead)
        box(R(x:side,y:61,width:w-side,height:1),c.rule)
        if !settingsOpen {
            let left=w-123-measure(mirror.status,11,.medium)
            glyph("dot",left-11,40,mirror.lastError.isEmpty ? c.success:c.coral)
            label(mirror.status,left,40,11,c.quiet,.medium)
            box(R(x:w-104,y:32,width:1,height:16),c.rule)
            glyph("search",w-80,39,c.quiet)
            glyph("more",w-40,40,c.quiet)
        }
    }
    func paint() {
        let c=ink
        box(bounds,c.bg)
        if needsToDraw(R(x:0,y:0,width:side,height:h)) {sidebar(c)}
        if !settingsOpen && mode=="edit" {drawEditor(c);return}
        if !needsToDraw(R(x:side,y:0,width:w-side,height:h)) {return}
        topbar(c)
        if let page=importing {paintImport(page,c);return}
        if settingsOpen {paintPreferences(c);return}
        let x=side+30, today=localDay(), date=today.stamp
        pageTitle(heading,x,94,c)
        let weekdays=language == .chinese ? ["周日","周一","周二","周三","周四","周五","周六"] : ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
        let items=tr("\(count) 项",count==1 ? "1 task":"\(count) tasks")
        let caption=scope=="today" ? tr("含逾期 · \(count) 项",items+" incl. overdue") : items
        label("\(date.dropFirst(5).replacingOccurrences(of:"-",with:" / "))  \(weekdays[today.weekday])    ·    \(caption)",w-30,96,12,c.quiet,.medium,language == .english ? 250:172,right:true)
        let bar=entryRect, y=bar.midY
        box(bar,skin == .pine ? .white:c.side,12)
        box(bar,mode=="quick" ? c.accent.withAlphaComponent(0.43):c.accent,12,stroke:1)
        glyph(mode=="find" ? "search":"plus",x+20,y,c.accent)
        if mode=="quick" {
            let chip=targetRect
            box(chip,c.tint,8)
            glyph("dot",chip.minX+13,y,tag(targetName).color)
            label(displayName(targetName),chip.minX+24,y,12,c.text,.medium,49)
            line([P(x:chip.maxX-16,y:y-1.5),P(x:chip.maxX-13,y:y+1.5),P(x:chip.maxX-10,y:y-1.5)],c.quiet,1.3)
            box(R(x:w-69,y:y-14,width:31,height:28),c.accent,8)
            glyph("return",w-53.5,y,c.onAccent)
        } else {
            if mode=="folder" {glyph("check",w-86,y,c.accent)}
            glyph("close",w-51,y,c.quiet)
        }
        if count==0 {
            let mid=(w+side)/2, y=((mode=="quick" ? entryRect.minY:h)+taskTop)/2
            box(R(x:mid-38,y:y-76,width:76,height:76),c.tint,38)
            box(R(x:mid-23,y:y-61,width:46,height:46),c.soft,15)
            glyph(mode=="find" ? "search":"check",mid,y-38,c.accent)
            let empty=["all":tr("留一点空白给自己","Nothing on your plate"),"today":tr("今天的事都完成了","All done for today"),
                       "star":tr("还没有标星的任务","No starred tasks yet"),"done":tr("完成的任务会留在这里","Completed tasks appear here"),
                       "list":tr("清单还是空的","This list is empty")]
            centered(mode=="find" ? tr("没有匹配的任务","No matching tasks") : empty[scope]!,mid,y+22,16,c.text,.semibold)
            centered(mode=="find" ? tr("试试其他关键词","Try another search") : mode=="folder" ? tr("输入清单名称，按回车继续","Name the list, then press Return") : (scope=="star" ? tr("点一下任务右侧的星标","Click the star beside a task") : tr("在底部输入任务，按回车创建","Type a task below and press Return")),mid,y+49,12,c.quiet,.regular)
        } else {
            let card=R(x:x,y:taskTop,width:w-x-30,height:CGFloat(min(rows,tasks.count))*56)
            box(card,skin == .pine ? .white:c.side,14)
            let tomorrow=day(1)
            for (i,t) in tasks.prefix(rows).enumerated() {
                let r=rowRect(i), y=r.midY, done=t.flag("done"), due=t.str("due")
                if !needsToDraw(r.insetBy(dx:-1,dy:-1)) {continue}
                if selected==i || r.contains(hover) {box(r.insetBy(dx:3,dy:3),selected==i ? c.tint : c.hover,10)}
                if i>0 {box(R(x:r.minX+16,y:r.minY,width:r.width-32,height:0.6),c.rule)}
                glyph(done ? "done":"circle",r.minX+25,y,done ? rgb(0x218766) : c.quiet,solid:done)
                var meta=[String]()
                if scope != "list" {meta.append(displayName(t.str("list")))}
                if !t.str("note").isEmpty {meta.append(t.str("note").replacingOccurrences(of:"\n",with:" "))}
                let pinned=t.flag("pinned")
                let lead:CGFloat=pinned ? 69:48
                if pinned {glyph("pin",r.minX+54,y,c.accent)}
                let width=r.width-(due.isEmpty ? 96:189)-(lead-48)
                label(t.str("title"),r.minX+lead,y-(meta.isEmpty ? 0:9),14,done ? c.quiet:c.text,.semibold,width)
                label(meta.joined(separator:"  ·  "),r.minX+lead,y+12,11,c.quiet,.regular,width)
                if !due.isEmpty {
                    let short=due==date ? tr("今天","Today") : due==tomorrow ? tr("明天","Tomorrow") : due.prefix(4)==date.prefix(4) ? String(due.suffix(5)) : due
                    let color=done ? c.quiet : due<date ? c.coral : due==date ? c.accent : c.quiet
                    let tw=measure(short,11,.medium)+18
                    box(R(x:r.maxX-51-tw,y:y-11,width:tw,height:22),color.withAlphaComponent(0.09),7)
                    label(short,r.maxX-60,y,11,color,.medium,80,right:true)
                }
                glyph("star",r.maxX-25,y,t.flag("star") ? c.sun : c.quiet.withAlphaComponent(0.65),solid:t.flag("star"))
            }
            box(card,c.rule,14,stroke:1)
        }
        if count>rows {
            let span=CGFloat(rows)*56
            box(R(x:w-15,y:taskTop+span*CGFloat(offset)/CGFloat(count),width:3,height:span*CGFloat(rows)/CGFloat(count)),c.quiet.withAlphaComponent(0.45),1.5)
        }
        if !message.isEmpty {label(message,x,h-15,11,message.hasPrefix(tr("已添加","Added")) ? c.accent:c.coral,.medium,w-x-16)}
        paintToast(c)
    }
    func measure(_ s:String,_ size:CGFloat,_ weight:NSFont.Weight)->CGFloat {
        let raw=CTLineCreateWithAttributedString(NSAttributedString(string:s,attributes:[.font:boardFont(size,weight)]))
        return CGFloat(CTLineGetTypographicBounds(raw,nil,nil,nil))
    }
    func centered(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight) {
        label(s,x-measure(s,size,weight)/2,y,size,color,weight)
    }
}
