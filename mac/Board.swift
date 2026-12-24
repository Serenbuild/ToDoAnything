import AppKit
final class Board: NSView, NSTextFieldDelegate {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    let mirror = Mirror()
    let scopes = ["all","today","star","done"]
    var names:[String] {[tr("全部待办","All Tasks"),tr("今天","Today"),tr("重要","Important"),tr("已完成","Completed")]}
    let side:CGFloat = 198
    var scope = "all", list = "", search = ""
    var offset = 0, listOffset = 0, count = 0, selected = -1
    var counts = [0,0,0,0], tasks = [Dict](), lists = [Dict]()
    var hover = P(x:-1,y:-1), wheel:CGFloat = 0
    var track: NSTrackingArea?
    var fields = [NSTextField]()
    var mode = "", message = ""
    var quickTarget:String?
    lazy var updates=Updates(self)
    var updateOpen=false
    var importing:ImportPage?
    lazy var quickField=NSTextField(frame:.zero)
    var inboxCount=0, colorRow=0
    var colorList:String?
    var listColors:[String:Int] = measuring ? [:] : (UserDefaults.standard.dictionary(forKey:"listColors") as? [String:Int] ?? [:])
    var popup:Popup?
    var toastTimer:Timer?
    var draft = Dict(), undoTask: Dict?
    var skin:Skin = .rose
    var ink=Skin.rose.palette
    let feedback=Feedback()
    var settingsOpen=false, soundError=false
    var focusIndex:Int?
    var w:CGFloat { bounds.width }
    var h:CGFloat { bounds.height }
    var rows:Int { min(24,max(1,Int((h-126-60-25)/56))) }
    var folderRows:Int { min(23,max(1,Int((h-380)/33)-1)) }
    var heading:String { scope == "list" ? displayName(list) : names[scopes.firstIndex(of:scope) ?? 0] }

    func load(reset:Bool = false) {
        if reset { offset=0; selected = -1 }
        let r = call(["cmd":"view","preview":true,"scope":scope,"list":list,"day":day(),"search":search,"offset":offset,"listOffset":listOffset,"limit":rows])
        if !r.str("error").isEmpty { message = r.str("error"); needsDisplay = true; return }
        count = r.num("count")
        inboxCount = r.num("inbox")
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
    override func hitTest(_ point:P)->NSView? {
        // Route outside clicks to the menu, including clicks over the field editor.
        if let popup=popup,frame.contains(point) {return popup}
        return super.hitTest(point)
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
        if settingsOpen || popup != nil {hover=p;return}
        if colorList != nil && (paletteRect.contains(p) || paletteRect.contains(hover)) {needsDisplay=true}
        let from=hoverFrame(hover), to=hoverFrame(p)
        if from != to {
            if let r=from {setNeedsDisplay(r)}
            if let r=to {setNeedsDisplay(r)}
        }
        hover=p
    }
    func hoverFrame(_ p:P)->R? {
        if p.x<side {
            if settingsRect.contains(p) {return settingsRect}
            let i=navRectIndex(p)
            guard i>=0 else {return nil}
            return i<4 ? navRect(i):folderRect(i-4)
        }
        let i=rowRectIndex(p)
        return tasks.indices.contains(i) ? rowRect(i):nil
    }
    func navRectIndex(_ p:P)->Int {
        if let i=(0..<4).first(where:{navRect($0).contains(p)}) {return i}
        return sidebarLists.indices.first(where:{folderRect($0).contains(p)}).map{$0+4} ?? -1
    }
    func rowRectIndex(_ p:P)->Int {(0..<rows).first(where:{rowRect($0).contains(p)}) ?? -1}
    override func mouseExited(with event:NSEvent) { hover=P(x:-1,y:-1);needsDisplay=true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance();needsDisplay=true }
    override func setFrameSize(_ newSize:NSSize) {
        if newSize != frame.size {popup?.close()}
        let previousRows=rows
        super.setFrameSize(newSize)
        if rows != previousRows && window != nil {load()}
        positionFields()
        needsDisplay=true
    }

    func drawEditor(_ c:Ink) {
        let x=side+32
        label(draft.str("id").isEmpty ? tr("新建任务","New Task") : tr("编辑任务","Edit Task"),x,42,22,c.text,.bold)
        glyph("close",w-42,43,c.quiet)
        for (i,name) in [tr("任务","Task"),tr("清单","List"),tr("截止日期","Due date"),tr("备注","Notes")].enumerated() {
            let y=CGFloat(i)*65+83
            label(name,x,y,12,c.quiet,.medium)
            box(R(x:x,y:y+13,width:w-x-31,height:35),c.side,8)
            box(R(x:x,y:y+13,width:w-x-31,height:35),c.rule,8,stroke:1)
        }
        label(tr("选取清单  ⌄","Choose list  ⌄"),w-42,148,12,c.accent,.medium,120,right:true)
        for (i,s) in [tr("今天","Today"),tr("明天","Tomorrow"),tr("清除","Clear")].enumerated() {label(s,x+97+CGFloat(i)*datePitch,213,12,c.accent,.medium)}
        label(message,x,h-83,12,c.coral,.regular,w-x-25)
        if !draft.str("id").isEmpty {label(tr("删除任务","Delete task"),x,h-44,13,c.coral)}
        glyph("star",w-239,h-44,draft.flag("star") ? c.sun : c.quiet,solid:draft.flag("star"))
        label(tr("取消","Cancel"),w-186,h-44,13,c.quiet)
        box(R(x:w-120,y:h-62,width:89,height:36),c.accent,9)
        centered(tr("保存","Save"),w-75.5,h-44,13,c.onAccent,.semibold)
    }
    var datePitch:CGFloat {language == .english ? 70:54}
    func positionFields() {
        for (i,f) in fields.enumerated() {
            let lineHeight=ceil(f.intrinsicContentSize.height)
            let top=entryRect.midY-lineHeight/2
            switch mode {
            case "edit":f.frame=R(x:side+41,y:104+CGFloat(i)*65,width:max(50,w-side-82),height:23)
            case "quick":f.frame=R(x:side+68,y:top,width:w-side-241,height:lineHeight)
            default:f.frame=R(x:side+68,y:top,width:w-side-(mode=="find" ? 145:176),height:lineHeight)
            }
        }
    }
    func end() {
        clearFields()
        start("quick")
    }
    private func clearFields() {
        colorList=nil
        window?.makeFirstResponder(self)
        for f in fields {f.nextKeyView=nil;f.delegate=nil;f.removeFromSuperview()}
        if mode=="edit" {original=nil;draft=[:]}
        fields.removeAll();mode="";message=""
        if !search.isEmpty {search="";load(reset:true)}
        needsDisplay=true
    }
    func start(_ kind:String,_ task:Dict = [:]) {
        if mode=="edit" {return}
        if kind=="quick" && mode=="quick" {
            selected = -1;needsDisplay=true
            window?.makeFirstResponder(fields.first)
            return
        }
        if !mode.isEmpty {clearFields()}
        mode=kind
        draft=task
        for (i,hint) in fieldHints(kind).enumerated() {
            let field=kind=="quick" ? quickField:NSTextField(frame:.zero)
            field.placeholderString=hint
            field.isBordered=false;field.drawsBackground=false
            field.focusRingType = .none
            field.font = kind=="quick" ? boardFont(13,.regular) : .systemFont(ofSize:14)
            field.textColor=ink.text
            field.usesSingleLineMode=true
            field.lineBreakMode = .byTruncatingTail
            field.delegate=self
            if kind=="quick" {styleQuickField()}
            if kind=="edit" {
                let value=task.str(["title","list","due","note"][i])
                field.stringValue=i==1 ? displayName(value) : value
            }
            fields.append(field);addSubview(field)
        }
        if fields.count>1 { for (i,f) in fields.enumerated(){f.nextKeyView=fields[(i+1)%fields.count]} }
        positionFields()
        window?.makeFirstResponder(fields[0]);needsDisplay=true
    }
    func fieldHints(_ kind:String)->[String] {
        if kind=="edit" {return [tr("要做什么？","What needs doing?"),tr("输入清单名称","List name"),"YYYY-MM-DD",tr("添加备注","Add notes")]}
        if kind=="find" {return [tr("搜索当前视图","Search this view")]}
        if kind=="folder" {return [tr("新清单名称","New list name")]}
        return [tr("添加任务，按回车创建","Add a task, then press Return")]
    }
    // Switches in place: open drafts keep their text and stored data is never rewritten.
    func useLanguage(_ value:Language) {
        guard value != language else {return}
        let shownList=mode=="edit" ? storedList(fields[1].stringValue,original:draft.str("list")) : nil
        language=value
        if !measuring {UserDefaults.standard.set(value.rawValue,forKey:"language")}
        if case .failed=updates.phase {updates.phase = .idle}
        updates.hint="";message=""
        if let stored=shownList {fields[1].stringValue=displayName(stored)}
        for (field,hint) in zip(fields,fieldHints(mode)) {field.placeholderString=hint}
        if mode=="quick" {styleQuickField()}
        (NSApp.delegate as? App)?.buildMenu()
        needsDisplay=true
    }
    func styleQuickField() {
        quickField.placeholderAttributedString=NSAttributedString(string:fieldHints("quick")[0],
            attributes:[.foregroundColor:ink.quiet,.font:boardFont(13,.regular)])
    }
    func controlTextDidBeginEditing(_ obj:Notification) {
        if colorList != nil {colorList=nil;needsDisplay=true}
    }
    func controlTextDidChange(_ obj:Notification) {
        if mode=="quick" && !message.isEmpty {message="";needsDisplay=true}
        if mode=="find" { search=fields[0].stringValue; load(reset:true) }
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector)->Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            if mode=="quick" {window?.makeFirstResponder(self);message="";needsDisplay=true}
            else {end()}
            return true
        }
        if mode=="quick" && selector == #selector(NSResponder.moveDown(_:)) && textView.string.isEmpty {
            window?.makeFirstResponder(self)
            selected=tasks.isEmpty ? -1:0
            needsDisplay=true
            return true
        }
        if selector == #selector(NSResponder.insertNewline(_:)) {
            if mode=="find" {
                if let first=tasks.first {openTask(first)}
            } else {commit()}
            return true
        }
        return false
    }
    func newTask()->Dict {
        ["list":targetName,"due":scope=="today" ? day():"","star":scope=="star"]
    }
    @discardableResult func persist(_ t:Dict,old:Dict?=nil,quick:Bool=false)->Bool {
        let result=call(["cmd":"save","task":t])
        if !result.str("error").isEmpty {message=result.str("error");needsDisplay=true;return false}
        let saved=result["task"] as! Dict
        var back=old ?? saved
        if old==nil {back["deleted"]=true}
        back["version"]=saved["version"];back["writer"]=saved["writer"]
        clearToast()
        undoTask=back
        message=""
        mirror.schedule()
        if quick && scope=="done" {scope="all"}
        load(reset:quick)
        if quick && !tasks.prefix(rows).contains(where:{$0.str("id")==saved.str("id")}) {
            message=tr("已添加到「","Added to “")+displayName(targetName)+tr("」","”")
        }
        return true
    }
    func commit() {
        guard !fields.isEmpty else {return}
        let title=fields[0].stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        if title.isEmpty {
            if mode != "quick" {message=tr("请先输入名称","Enter a name first");needsDisplay=true}
            return
        }
        if mode=="folder" {
            var t=newTask();t["list"]=storedList(title,original:"")
            start("edit",t);return
        }
        var t=mode=="edit" ? draft : newTask()
        t["title"]=title
        if mode=="edit" {
            for (i,k) in ["list","due","note"].enumerated() {t[k]=fields[i+1].stringValue.trimmingCharacters(in:.whitespacesAndNewlines)}
            t["list"]=storedList(t.str("list"),original:draft.str("list"))
        }
        let old=t.str("id").isEmpty ? nil : original
        if mode=="quick" {
            if persist(t,quick:true) {
                fields[0].stringValue=""
                if let editor=fields[0].currentEditor() {editor.string=""}
                else {window?.makeFirstResponder(fields[0])}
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
    func fullTask(_ item:Dict)->Dict? {
        guard item.flag("preview") else {return item}
        let response=call(["cmd":"fullTask","id":item.str("id"),"writer":item.str("writer"),"version":item.num("version")])
        guard let full=response["task"] as? Dict else {
            message=response.str("error");load();return nil
        }
        return full
    }
    func openTask(_ item:Dict) {
        guard let full=fullTask(item) else {return}
        original=full;start("edit",full)
    }
    func toggle(_ key:String,_ row:Dict) {
        guard let t=fullTask(row) else {return}
        var item=t;item[key] = !t.flag(key)
        guard persist(item,old:t) else {return}
        if key=="pinned" && item.flag(key) && offset>0 {load(reset:true)}
        if key=="done" && item.flag("done") {feedback.play(feedback.selection)}
        if key=="deleted" {
            if mode=="edit" {end()}
            showDeletion()
        }
    }
    func choose(_ code:String,_ folder:String="") {
        guard mode != "edit" else {return}
        if mode != "quick" {end()}
        scope=code;list=folder;quickTarget=nil;message=""
        window?.makeFirstResponder(fields.first)
        load(reset:true)
    }
    func fillList(_ name:String) {
        if mode=="edit" {fields[1].stringValue=displayName(name)}
        else if mode=="quick" {
            if scope=="list" {choose("list",name)}
            else {
                quickTarget=name
                window?.makeFirstResponder(quickField)
                needsDisplay=true
            }
        }
    }
    override func rightMouseDown(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        if let i=sidebarLists.indices.first(where:{folderRect($0).contains(p)}) {openColors(i)}
        else {dismissColors();taskMenu(at:p)}
    }
    override func mouseDown(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        let x=p.x,y=p.y
        if colorList != nil {pickColor(p);return}
        if y<26 {window?.performDrag(with:event);return}
        if importing != nil {importClick(p);return}
        if settingsOpen {settingsClick(p);return}
        if settingsRect.contains(p) {showSettings();return}
        if mode=="edit" {
            if y<64 && x>w-70 {end()}
            if y>133 && y<161 && x>w-140 {listMenu(p);return}
            if y>196 && y<227 && x>side+119 && x<side+121+3*datePitch {
                let i=Int((x-side-119)/datePitch);fields[2].stringValue=i>=2 ? "" : day(i)
            }
            if abs(y-(h-44))<22 {
                if x>w-133 {commit()}
                else if x>w-207 {end()}
                else if x>w-268 {draft["star"] = !draft.flag("star");needsDisplay=true}
                else if x>side && x<side+116 && !draft.str("id").isEmpty {toggle("deleted",original ?? draft)}
            }
            return
        }
        if toastTimer != nil && toastRect.contains(p) {
            if x>=toastRect.minX+98 {undoLast()} else {clearToast()}
            return
        }
        if x<side {
            for i in 0..<4 where navRect(i).contains(p) {choose(scopes[i]);return}
            if y>h-87 && y<h-63 && (listOffset>0 || lists.count>folderRows) {
                if x<side/2 {listOffset=max(0,listOffset-folderRows)} else if lists.count>folderRows {listOffset+=folderRows};load();return
            }
            if y>258 && y<293{start("folder");return}
            for (i,f) in sidebarLists.enumerated() where folderRect(i).contains(p) {
                if abs(x-32)<13 || event.modifierFlags.contains(.control) {openColors(i);return}
                choose("list",f.str("name"));return
            }
            return
        }
        if y<62 {
            if x>w-61 {menuAt(p)}
            else if x>w-106 {start("find")}
            else if x>w-230 {menuAt(p)}
            else {window?.performDrag(with:event)}
            return
        }
        if y<taskTop && !entryRect.contains(p) {window?.performDrag(with:event);return}
        if entryRect.contains(p) {
            if mode=="quick" {
                if x>w-73 {commit()}
                else if targetRect.contains(p) {listMenu(p)}
                else {window?.makeFirstResponder(fields.first)}
            } else if abs(x-(w-51))<=17 {end()}
            else if mode=="folder" && abs(x-(w-86))<=17 {commit()}
            return
        }
        if event.modifierFlags.contains(.control) {taskMenu(at:p);return}
        for (i,t) in tasks.prefix(rows).enumerated() {
            let r=rowRect(i)
            if !r.contains(p) {continue}
            if x<r.minX+45 {toggle("done",t)}
            else if x>r.maxX-45 {toggle("star",t)}
            else {openTask(t)}
            return
        }
        end()
    }
    override func scrollWheel(with event:NSEvent) {
        if mode=="edit" || settingsOpen {return}
        dismissColors()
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
        if colorList != nil {dismissColors();return}
        if settingsOpen {
            if importing != nil {if event.keyCode==53 {closeImport()};return}
            if updateOpen {
                if event.keyCode==53 && !updates.installing {updateOpen=false;needsDisplay=true}
                return
            }
            if [53,36].contains(event.keyCode) {leaveSettings()}
            return
        }
        switch event.keyCode {
        case 125,126:
            let target=selected+(event.keyCode==125 ? 1:-1)
            if target>=rows && offset+rows<count {offset+=1;load()}
            else if target<0 && offset>0 {offset-=1;load()}
            else {selected=max(0,min(target,min(rows,count)-1));needsDisplay=true}
        case 36: if tasks.indices.contains(selected) {openTask(tasks[selected])} else {start("quick")}
        case 49: if tasks.indices.contains(selected) {toggle("done",tasks[selected])}
        case 53: selected = -1;start("quick");needsDisplay=true
        default: super.keyDown(with:event)
        }
    }
    override func performKeyEquivalent(with event:NSEvent)->Bool {
        guard event.modifierFlags.contains(.command) else {return super.performKeyEquivalent(with:event)}
        popup?.close()
        dismissColors()
        if event.charactersIgnoringModifiers=="," {showSettings();return true}
        if settingsOpen {return super.performKeyEquivalent(with:event)}
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "n":start(event.modifierFlags.contains(.shift) ? "folder":"quick")
        case "f":start("find")
        case "z" where (mode=="quick" || mode=="find") && (toastTimer != nil || fields.first?.stringValue.isEmpty == true):
            undoLast()
        case "1","2","3","4":choose(scopes[Int(event.charactersIgnoringModifiers!)!-1])
        default:return super.performKeyEquivalent(with:event)
        }
        return true
    }
}
