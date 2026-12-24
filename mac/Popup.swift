import AppKit

struct Choice {
    let title:String, icon:String, hint:String, list:String
    let action:(Board)->Void
    init(_ title:String,_ icon:String,_ hint:String="",list:String="",_ action:@escaping (Board)->Void) {
        self.title=title;self.icon=icon;self.hint=hint;self.list=list;self.action=action
    }
}

// A single transient surface above the fields. No extra window or global event monitor.
final class Popup:NSView {
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    let choices:[Choice], width:CGFloat, capacity:Int
    var offset=0, hot = -1
    weak var previous:NSTextField?
    var selection:NSRange?
    var wheel:CGFloat=0
    var board:Board? {superview as? Board}
    static let rowPitch:CGFloat=34
    var pitch:CGFloat {Self.rowPitch}
    var card:R {R(x:6,y:6,width:width,height:CGFloat(capacity)*pitch+16)}
    func row(_ i:Int)->R {
        R(x:card.minX+7,y:card.minY+8+CGFloat(i-offset)*pitch,width:width-14,height:pitch)
    }
    init(_ owner:Board,_ entries:[Choice],at point:P,width:CGFloat,index:Int=0,above:Bool=false) {
        let pitch=Self.rowPitch
        choices=entries;self.width=width
        let available=above ? point.y-47:owner.h-74
        capacity=max(1,min(entries.count,Int(available/pitch)))
        let height=CGFloat(capacity)*pitch+16
        let x=min(max(12,point.x),owner.w-width-12)
        let anchor=above ? point.y-height:point.y
        let y=min(max(30,anchor),owner.h-height-14)
        // The backing surface covers only the card and its shadow, also on Retina.
        super.init(frame:R(x:floor(x)-6,y:floor(y)-6,width:width+12,height:height+15))
        offset=max(0,min(entries.count-capacity,index-capacity/2))
        previous=owner.fields.first(where:{$0.currentEditor() != nil})
        selection=previous?.currentEditor()?.selectedRange
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.inVisibleRect,.activeInKeyWindow,.mouseMoved,.mouseEnteredAndExited],owner:self,userInfo:nil))
    }
    required init?(coder:NSCoder){fatalError()}
    func close() {
        guard let b=board else {return}
        let host=b.window
        b.popup=nil
        let damage=frame
        removeFromSuperview()
        if let field=previous,field.superview===b,!field.isHidden {
            host?.makeFirstResponder(field)
            if let s=selection,NSMaxRange(s)<=field.stringValue.utf16.count {field.currentEditor()?.selectedRange=s}
        } else {host?.makeFirstResponder(b)}
        b.setNeedsDisplay(damage)
    }
    func activate(_ index:Int) {
        guard let b=board,choices.indices.contains(index) else {close();return}
        let choice=choices[index]
        close()
        choice.action(b)
    }
    func hit(_ event:NSEvent)->Int {
        let p=convert(event.locationInWindow,from:nil)
        let i=offset+Int(floor((p.y-card.minY-8)/pitch))
        return i>=offset && i<offset+capacity && choices.indices.contains(i) && row(i).contains(p) ? i : -1
    }
    override func mouseMoved(with event:NSEvent) {
        let i=hit(event)
        if hot != i {hot=i;needsDisplay=true}
    }
    override func mouseExited(with event:NSEvent) {hot = -1;needsDisplay=true}
    override func mouseDown(with event:NSEvent) {activate(hit(event))}
    override func rightMouseDown(with event:NSEvent) {close()}
    override func scrollWheel(with event:NSEvent) {
        wheel -= event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1:pitch)
        let n=Int(wheel/pitch)
        wheel -= CGFloat(n)*pitch
        offset=max(0,min(choices.count-capacity,offset+n));hot=hit(event);needsDisplay=true
    }
    override func keyDown(with event:NSEvent) {
        switch event.keyCode {
        case 53:close()
        case 36,76:if hot>=0 {activate(hot)}
        case 125,126:
            let down=event.keyCode==125
            hot=hot<0 ? offset+(down ? 0:capacity-1) : (hot+(down ? 1:choices.count-1))%choices.count
            offset=max(0,min(hot,max(offset,hot-capacity+1)))
            needsDisplay=true
        default: break
        }
    }
    override func draw(_ dirtyRect:R) {
        guard let b=board else {return}
        let c=b.ink
        offset=min(offset,choices.count-capacity)
        let r=card
        for d in 1...5 {
            let n=CGFloat(d)
            box(r.insetBy(dx:-n,dy:-n).offsetBy(dx:0,dy:3),NSColor.black.withAlphaComponent(0.022),14+n)
        }
        box(r,c.side,14);box(r,c.rule,14,stroke:1)
        for i in offset..<(offset+capacity) {
            let item=choices[i], rect=row(i), y=rect.midY
            let danger=item.icon=="trash", active=hot==i
            let color=danger ? c.coral : (active ? c.accent:c.text)
            if active {box(rect.insetBy(dx:0,dy:1),danger ? c.coral.withAlphaComponent(0.1):c.tint,8)}
            if item.icon=="list" {glyph("list",rect.minX+17,y,b.tag(item.list).color)}
            else {glyph(item.icon,rect.minX+17,y,danger ? c.coral:c.accent)}
            let extra:CGFloat=item.hint.isEmpty ? 0:48
            label(item.title,rect.minX+36,y,13,color,.medium,rect.width-48-extra)
            if !item.hint.isEmpty {label(item.hint,rect.maxX-11,y,11,c.quiet,.medium,48,right:true)}
        }
        if choices.count>capacity {
            let step=(r.height-16)/CGFloat(choices.count)
            box(R(x:r.maxX-5,y:r.minY+8+CGFloat(offset)*step,width:2,height:max(5,CGFloat(capacity)*step)),c.quiet,1)
        }
    }
}

extension Board {
    func present(_ entries:[Choice],at point:P,width:CGFloat,index:Int=0,above:Bool=false) {
        popup?.close()
        dismissColors()
        let panel=Popup(self,entries,at:point,width:width,index:index,above:above)
        popup=panel
        addSubview(panel)
        window?.makeFirstResponder(panel)
    }
    func menuAt(_ p:P) {
        var actions=[Choice(tr("设置","Settings"),"settings","⌘ ,"){$0.showSettings()},
                     Choice(tr("检查更新","Check for Updates"),"sync"){$0.checkUpdates()},
                     Choice(tr("新建任务","New Task"),"plus"){$0.detail()},
                     Choice(tr("新建清单","New List"),"folder","⇧⌘N"){$0.folderAction()}]
        if undoTask != nil {actions.append(Choice(tr("撤销上一步","Undo"),"undo","⌘ Z"){$0.undoLast()})}
        if mirror.folder==nil {
            actions.append(Choice(tr("启用 iCloud Drive / 文件夹同步","Turn on iCloud / folder sync"),"sync"){$0.enable()})
        } else {
            actions += [Choice(tr("立即同步","Sync Now"),"sync"){$0.syncNow()},
                        Choice(tr("在访达中显示同步文件夹","Show sync folder in Finder"),"folder"){$0.reveal()},
                        Choice(tr("停用同步，保留本机数据","Stop syncing, keep local data"),"close"){$0.disable()}]
        }
        actions += [Choice(tr("导入 Microsoft To Do","Import from Microsoft To Do"),"import"){$0.chooseMicrosoftFile()},
                    Choice(tr("导出本地备份","Export Backup"),"export"){$0.backup()},Choice(tr("合并备份","Merge Backup"),"import"){$0.restore()}]
        present(actions,at:P(x:w-292,y:57),width:262)
    }
    func listMenu(_ p:P) {
        let response=call(["cmd":"listNames"])
        guard let names=response["names"] as? [String] else {message=response.str("error");needsDisplay=true;return}
        let current=mode=="edit" ? listName(storedList(fields[1].stringValue,original:draft.str("list"))) : targetName
        let all=[inboxName]+names
        let entries=all.map {name in Choice(displayName(name),"list",name==current ? "✓":"",list:name){$0.fillList(name)}}
        present(entries,at:P(x:w-251,y:mode=="quick" ? entryRect.minY-9:p.y+17),
                width:220,index:all.firstIndex(of:current) ?? 0,above:mode=="quick")
    }
    func taskMenu(at p:P) {
        guard !settingsOpen,mode != "edit",let i=tasks.prefix(rows).indices.first(where:{rowRect($0).contains(p)}) else {return}
        // Capture the task and revision, not an index that could change during a sync.
        let t=tasks[i]
        let actions=[
            Choice(t.flag("pinned") ? tr("取消置顶","Unpin"):tr("置顶","Pin"),"pin"){$0.toggle("pinned",t)},
            Choice(t.flag("done") ? tr("恢复待办","Reopen"):tr("标记完成","Mark as done"),"done"){$0.toggle("done",t)},
            Choice(t.flag("star") ? tr("取消重要","Remove star"):tr("标为重要","Add star"),"star"){$0.toggle("star",t)},
            Choice(tr("编辑任务","Edit Task"),"edit"){$0.openTask(t)},
            Choice(tr("删除任务","Delete Task"),"trash"){$0.toggle("deleted",t)}
        ]
        present(actions,at:P(x:p.x+3,y:p.y+3),width:174)
    }
    var toastRect:R {R(x:(side+w-208)/2,y:mode=="quick" ? entryRect.minY-54:h-79,width:208,height:42)}
    func clearToast() {
        toastTimer?.invalidate();toastTimer=nil
        needsDisplay=true
    }
    func showDeletion() {
        clearToast()
        toastTimer=Timer.scheduledTimer(withTimeInterval:3.5,repeats:false){[weak self] _ in self?.clearToast()}
    }
    func paintToast(_ c:Ink) {
        guard toastTimer != nil else {return}
        let r=toastRect
        box(r.offsetBy(dx:0,dy:3),NSColor.black.withAlphaComponent(0.08),13)
        box(r,c.text,13)
        glyph("trash",r.minX+22,r.midY,c.bg)
        label(tr("已删除","Deleted"),r.minX+40,r.midY,13,c.bg,.medium)
        box(R(x:r.minX+98,y:r.minY+12,width:1,height:18),c.bg.withAlphaComponent(0.28))
        label(tr("撤销","Undo"),r.minX+115,r.midY,13,c.bg,.semibold)
        label("⌘ Z",r.maxX-15,r.midY,11,c.bg.withAlphaComponent(0.82),.medium,40,right:true)
    }
}
