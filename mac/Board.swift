import AppKit
final class Board: NSView, NSTextFieldDelegate {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    let mirror = Mirror()
    let scopes = ["all","today","star","done"]
    let names = ["全部待办","今天","重要","已完成"]
    let side:CGFloat = 184
    var scope = "all", list = "", search = ""
    var offset = 0, listOffset = 0, count = 0, selected = -1
    var counts = [0,0,0,0], tasks = [Dict](), lists = [Dict]()
    var hover = P(x:-1,y:-1), wheel:CGFloat = 0
    var track: NSTrackingArea?
    var fields = [NSTextField]()
    var mode = "", message = ""
    var draft = Dict(), undoTask: Dict?
    var ink: Ink { Ink(dark: effectiveAppearance.bestMatch(from: [.darkAqua,.aqua]) == .darkAqua) }
    var w:CGFloat { bounds.width }
    var h:CGFloat { bounds.height }
    var rows:Int { min(24,max(1,Int((h-164)/50))) }
    var folderRows:Int { min(23,max(1,Int((h-314)/33))) }
    var heading:String { scope == "list" ? list : names[scopes.firstIndex(of:scope) ?? 0] }

    func load(reset:Bool = false) {
        if reset { offset=0; selected = -1 }
        let r = call(["cmd":"view","scope":scope,"list":list,"day":day(),"search":search,"offset":offset,"listOffset":listOffset,"limit":rows])
        if !r.str("error").isEmpty { message = r.str("error"); needsDisplay = true; return }
        count = r.num("count")
        tasks = r["tasks"] as? [Dict] ?? []
        counts = r["counts"] as? [Int] ?? [0,0,0,0]
        lists = r["lists"] as? [Dict] ?? []
        if listOffset > 0 && lists.count < folderRows {
            listOffset=lists.isEmpty ? 0 : max(0,listOffset - (folderRows-lists.count)); load();return
        }
        if offset > max(0,count-rows) { offset = max(0,count-rows);load();return }
        if selected >= min(tasks.count,rows) {selected = -1}
        needsDisplay = true
    }
    override func draw(_ dirtyRect:R) { autoreleasepool { paint() } }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old=track {removeTrackingArea(old)}
        let t=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.activeInKeyWindow,.mouseMoved,.mouseEnteredAndExited],owner:self,userInfo:nil)
        addTrackingArea(t);track=t
    }
    override func mouseMoved(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        if (p.x<side) != (hover.x<side) || (p.x<side ? navRectIndex(p) != navRectIndex(hover) : rowRectIndex(p) != rowRectIndex(hover)) {needsDisplay=true}
        hover=p
    }
    func navRectIndex(_ p:P)->Int {
        if let i=(0..<4).first(where:{navRect($0).contains(p)}) {return i}
        return (0..<folderRows).first(where:{folderRect($0).contains(p)}).map{$0+4} ?? -1
    }
    func rowRectIndex(_ p:P)->Int {(0..<rows).first(where:{rowRect($0).contains(p)}) ?? -1}
    override func mouseExited(with event:NSEvent) { hover=P(x:-1,y:-1);needsDisplay=true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance();needsDisplay=true }
    override func setFrameSize(_ newSize:NSSize) {
        let previousRows=rows
        super.setFrameSize(newSize)
        if rows != previousRows && window != nil {load()}
        positionFields()
        needsDisplay=true
    }

    func drawEditor(_ c:Ink) {
        let x=side+32
        label(draft.str("id").isEmpty ? "新建任务" : "编辑任务",x,42,22,c.text,.bold)
        glyph("close",w-42,43,c.quiet)
        for (i,name) in ["任务","清单","截止日期","备注"].enumerated() {
            let y=CGFloat(i)*65+83
            label(name,x,y,12,c.quiet,.medium)
            box(R(x:x,y:y+13,width:w-x-31,height:35),c.side,8)
        }
        if !lists.isEmpty { label("选取清单  ⌄",w-42,148,12,c.green,.medium,120,right:true) }
        for (i,s) in ["今天","明天","清除"].enumerated() {label(s,x+97+CGFloat(i)*54,213,12,c.green,.medium)}
        label(message,x,h-83,12,c.coral,.regular,w-x-25)
        if !draft.str("id").isEmpty {label("删除任务",x,h-44,13,c.coral)}
        glyph("star",w-239,h-44,draft.flag("star") ? c.sun : c.quiet,solid:draft.flag("star"))
        label("取消",w-186,h-44,13,c.quiet)
        box(R(x:w-120,y:h-62,width:89,height:36),rgb(0x08795e),9)
        label("保存",w-89,h-44,13,.white,.semibold)
    }
    func positionFields() {
        for (i,f) in fields.enumerated() {
            switch mode {
            case "edit":f.frame=R(x:side+41,y:104+CGFloat(i)*65,width:max(50,w-side-82),height:23)
            case "find":f.frame=R(x:side+67,y:38,width:max(50,w-side-145),height:23)
            default:f.frame=R(x:side+66,y:h-50,width:max(50,w-side-141),height:23)
            }
        }
    }
    func end() {
        window?.makeFirstResponder(self)
        for f in fields {f.nextKeyView=nil;f.delegate=nil;f.removeFromSuperview()}
        fields.removeAll();mode="";message=""
        if !search.isEmpty {search="";load(reset:true)}
        needsDisplay=true
    }
    func start(_ kind:String,_ task:Dict = [:]) {
        if mode=="edit" {return}
        end()
        mode=kind
        draft=task
        let hints = kind=="edit" ? ["要做什么？","输入清单名称","YYYY-MM-DD","添加备注"] :
            [kind=="find" ? "搜索当前视图" : kind=="folder" ? "新清单名称" : "输入任务，回车保存"]
        for (i,hint) in hints.enumerated() {
            let field=NSTextField(frame:.zero)
            field.placeholderString=hint
            field.isBordered=false;field.drawsBackground=false
            field.focusRingType = .none
            field.font = .systemFont(ofSize:14)
            field.usesSingleLineMode=true
            field.lineBreakMode = .byTruncatingTail
            field.delegate=self
            if kind=="edit" {field.stringValue=task.str(["title","list","due","note"][i])}
            fields.append(field);addSubview(field)
        }
        if fields.count>1 { for (i,f) in fields.enumerated(){f.nextKeyView=fields[(i+1)%fields.count]} }
        positionFields()
        window?.makeFirstResponder(fields[0]);needsDisplay=true
    }
    func controlTextDidChange(_ obj:Notification) {
        if mode=="find" { search=fields[0].stringValue; load(reset:true) }
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector)->Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)) {end();return true}
        if selector == #selector(NSResponder.insertNewline(_:)) {
            if mode=="find" {
                if let first=tasks.first {openTask(first)}
            } else {commit()}
            return true
        }
        return false
    }
    func newTask()->Dict {
        ["list": scope=="list" ? list:"","due":scope=="today" ? day():"","star":scope=="star"]
    }
    @discardableResult func persist(_ t:Dict,old:Dict?=nil)->Bool {
        let result=call(["cmd":"save","task":t])
        if !result.str("error").isEmpty {message=result.str("error");needsDisplay=true;return false}
        let saved=result["task"] as! Dict
        var back=old ?? saved
        if old==nil {back["deleted"]=true}
        back["version"]=saved["version"];back["writer"]=saved["writer"]
        undoTask=back
        message=""
        mirror.schedule()
        load()
        return true
    }
    func commit() {
        guard !fields.isEmpty else {return}
        let title=fields[0].stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        if title.isEmpty {message="请先输入名称";needsDisplay=true;return}
        if mode=="folder" {
            var t=newTask();t["list"]=title
            start("edit",t);return
        }
        var t=mode=="edit" ? draft : newTask()
        t["title"]=title
        if mode=="edit" {
            for (i,k) in ["list","due","note"].enumerated() {t[k]=fields[i+1].stringValue.trimmingCharacters(in:.whitespacesAndNewlines)}
        }
        let old=t.str("id").isEmpty ? nil : original
        if mode=="quick" {
            if persist(t) {
                fields[0].stringValue=""
                if scope=="done" {scope="all"}
                load(reset:true)
            }
            return
        }
        guard persist(t,old:old) else {return}
        end()
        if old==nil {
            if scope=="done" {scope="all"}
            if !t.str("list").isEmpty {scope="list";list=t.str("list")}
            load(reset:true)
        }
    }
    var original:Dict?
    func openTask(_ item:Dict) {original=item;start("edit",item)}
    func toggle(_ key:String,_ t:Dict) {
        var item=t;item[key] = !t.flag(key)
        if mode=="find" {end()}
        if persist(item,old:t) && key=="deleted" {end();message="已删除  ·  ⌘ Z 撤销"}
    }
    func choose(_ code:String,_ folder:String="") {
        guard mode != "edit" else {return}
        end();scope=code;list=folder;load(reset:true)
    }
    @objc func fillList(_ item:NSMenuItem) {if mode=="edit" {fields[1].stringValue=item.title}}
    override func mouseDown(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        let x=p.x,y=p.y
        if y<26 {window?.performDrag(with:event);return}
        if mode=="edit" {
            if y<64 && x>w-70 {end()}
            if y>133 && y<161 && x>w-140 && !lists.isEmpty {
                let menu=NSMenu()
                for f in lists {
                    let item=menu.addItem(withTitle:f.str("name"),action:#selector(fillList(_:)),keyEquivalent:"")
                    item.target=self
                }
                menu.popUp(positioning:nil,at:p,in:self)
                return
            }
            if y>196 && y<227 && x>side+119 && x<side+283 {
                let i=Int((x-side-119)/54);fields[2].stringValue=i>=2 ? "" : day(i)
            }
            if abs(y-(h-44))<22 {
                if x>w-133 {commit()}
                else if x>w-207 {end()}
                else if x>w-268 {draft["star"] = !draft.flag("star");needsDisplay=true}
                else if x>side && x<side+116 && !draft.str("id").isEmpty {toggle("deleted",original ?? draft)}
            }
            return
        }
        if x<side {
            for i in 0..<4 where navRect(i).contains(p) {choose(scopes[i]);return}
            if y>h-42 {menuAt(p);return}
            if y>h-67 && (listOffset>0 || lists.count>folderRows) {
                listOffset=max(0,listOffset+(x<74 ? -folderRows:folderRows));load();return
            }
            if (y>210 && y<246) || (lists.isEmpty && y>246 && y<285){start("folder");return}
            for (i,f) in lists.prefix(folderRows).enumerated() where folderRect(i).contains(p) {
                choose("list",f.str("name"));return
            }
            return
        }
        if y<80 {
            if mode=="find" {end()}
            else if x>w-56 {menuAt(p)}
            else if x>w-103 {start("find")}
            else {window?.performDrag(with:event)}
            return
        }
        if y>h-70 {
            if (mode=="quick" || mode=="folder") && x>w-73 {commit()} else if mode != "quick" && mode != "folder" {start("quick")}
            return
        }
        for (i,t) in tasks.prefix(rows).enumerated() {
            let r=rowRect(i)
            if !r.contains(p) {continue}
            if x<r.minX+38 {toggle("done",t)}
            else if x>r.maxX-37 {toggle("star",t)}
            else {openTask(t)}
            return
        }
        end()
    }
    override func scrollWheel(with event:NSEvent) {
        if mode=="edit" {return}
        wheel -= event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1:40)
        let n=Int(wheel/32)
        if n==0 {return}
        wheel -= CGFloat(n)*32
        if convert(event.locationInWindow,from:nil).x<side {
            listOffset=max(0,min(listOffset+max(0,lists.count-folderRows),listOffset+n))
        } else {offset=max(0,min(count-rows,offset+n));selected = -1}
        load()
    }
    override func keyDown(with event:NSEvent) {
        switch event.keyCode {
        case 125,126:
            let target=selected+(event.keyCode==125 ? 1:-1)
            if target>=rows && offset+rows<count {offset+=1;load()}
            else if target<0 && offset>0 {offset-=1;load()}
            else {selected=max(0,min(target,min(rows,count)-1));needsDisplay=true}
        case 36: if tasks.indices.contains(selected) {openTask(tasks[selected])} else {start("quick")}
        case 49: if tasks.indices.contains(selected) {toggle("done",tasks[selected])}
        case 53: end();selected = -1
        default: super.keyDown(with:event)
        }
    }
    override func performKeyEquivalent(with event:NSEvent)->Bool {
        guard event.modifierFlags.contains(.command) else {return super.performKeyEquivalent(with:event)}
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "n":start(event.modifierFlags.contains(.shift) ? "folder":"quick")
        case "f":start("find")
        case "z" where mode=="":
            if let item=undoTask, persist(item) {undoTask=nil;message=""}
        case "1","2","3","4":choose(scopes[Int(event.charactersIgnoringModifiers!)!-1])
        default:return super.performKeyEquivalent(with:event)
        }
        return true
    }
}
