import AppKit

func probe(_ stage:String) {
    if measuring { print("\(stage) current_bytes=\(footprint(0)) peak_bytes=\(footprint(1))"); fflush(stdout) }
}

final class App: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var board: Board!
    func applicationDidFinishLaunching(_ notification:Notification) {
        autoreleasepool { startWindow() }
    }
    private func startWindow() {
        probe("app_ready")
        NSWindow.allowsAutomaticWindowTabbing=false
        do {try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])}
        catch {NSAlert(error:error).runModal();NSApp.terminate(nil);return}
        let menu=NSMenu()
        let app=NSMenu()
        let settings=app.addItem(withTitle:"设置…",action:#selector(App.preferences),keyEquivalent:",")
        settings.target=self
        app.addItem(withTitle:"检查更新…",action:#selector(App.upgrade),keyEquivalent:"").target=self
        app.addItem(.separator())
        app.addItem(withTitle:"隐藏 ToDoAnything",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"退出 ToDoAnything",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let appItem=NSMenuItem();menu.addItem(appItem);appItem.submenu=app
        let edit=NSMenu(title:"编辑")
        for (name,action,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:name,action:Selector(action),keyEquivalent:key)
        }
        let editItem=NSMenuItem();menu.addItem(editItem);editItem.submenu=edit
        NSApp.mainMenu=menu
        probe("menu")
        let rect=R(x:0,y:0,width:812,height:588)
        window=NSWindow(contentRect:rect,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.minSize=NSSize(width:684,height:520)
        window.title="ToDoAnything"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent=true
        window.isOpaque=true
        window.isReleasedWhenClosed=false
        window.isRestorable=false
        probe("window")
        board=Board(frame:rect)
        board.layerContentsRedrawPolicy = .onSetNeedsDisplay
        window.contentView=board
        board.useSkin(measuring ? .rose : Skin(rawValue:UserDefaults.standard.string(forKey:"skin") ?? "") ?? .rose)
        board.mirror.changed = { [weak self] in self?.board.load() }
        board.load()
        probe("loaded")
        window.center()
        window.animationBehavior = .none
        reclaim_pages()
        window.makeKeyAndOrderFront(nil)
        board.start("quick")
        probe("visible")
        NSApp.activate(ignoringOtherApps:true)
        NotificationCenter.default.addObserver(self,selector:#selector(dayChanged),name:.NSCalendarDayChanged,object:nil)
        DispatchQueue.main.async {reclaim_pages()}
        if measuring {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45){self.exercise()}
        } else if let path=UserDefaults.standard.string(forKey:"syncDirectory") {
            board.mirror.connect(URL(fileURLWithPath:path))
        }
    }
    @objc func upgrade(){board.checkUpdates()}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if board?.updateOpen==true && board.updates.installing {return .terminateCancel}
        return .terminateNow
    }
    func applicationWillTerminate(_ notification:Notification){
        board?.updates.cancel()
    }
    @objc func preferences(){board.showSettings()}
    @objc func dayChanged(){board.load()}
    func applicationDidBecomeActive(_ notification:Notification) {
        guard board != nil else {return}
        board.load()
        board.mirror.schedule()
    }
    func applicationDidResignActive(_ notification:Notification) {
        board?.popup?.close()
        reclaim_pages()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func metric(_ stage:String) {
        window.displayIfNeeded()
        print("\(stage) current_bytes=\(footprint(0)) peak_bytes=\(footprint(1))")
        fflush(stdout)
    }
    func exercise(){
        let b=board!
        metric("launch")
        if CommandLine.arguments.contains("--long-notes") {
            // Separate process to expose transient peaks hidden by short, single-line tasks.
            let note=String(repeating:"松林",count:2500)
            for i in 0..<512 {
                autoreleasepool {
                    precondition(call(["cmd":"save","task":["title":"长备注 \(i)","note":note]])["error"]==nil)
                }
            }
            metric("long_seed")
            for i in [0,96,240,400,500] {
                autoreleasepool {b.offset=i;b.load();b.displayIfNeeded()}
            }
            metric("long_scroll")
            b.toggle("star",b.tasks[0])
            b.offset=0;b.load()
            precondition(b.tasks[0].flag("star"))
            b.openTask(b.tasks[0])
            precondition(b.fields[3].stringValue==note)
            b.commit()
            metric("long_edit")
            try? FileManager.default.removeItem(at:root)
            exit(0)
        }
        autoreleasepool {
            precondition(b.mode=="quick" && b.sidebarLists[0].str("name")==inboxName)
            let input=b.fields[0]
            func enter(_ text:String) {
                let editor=input.currentEditor() as! NSTextView
                editor.insertText(text,replacementRange:NSRange(location:0,length:editor.string.utf16.count))
                editor.doCommand(by:#selector(NSResponder.insertNewline(_:)))
                precondition(input.currentEditor() != nil && input.stringValue.isEmpty)
            }
            enter("整理本周会议纪要")
            precondition(b.count==1 && b.inboxCount==1)
            enter("整理旅行照片")
            precondition(b.count==2 && b.inboxCount==2 && b.tasks[0].str("list")==inboxName)
            b.choose("list",inboxName)
            precondition(b.count==2)
            let destination="工作"
            b.choose("today");b.fillList(destination)
            precondition(b.newTask().str("due")==day() && b.targetName=="工作")
            b.choose("star");b.fillList(destination)
            precondition(b.newTask().flag("star") && b.targetName=="工作")
            b.choose("all")
            precondition(b.targetName==inboxName)
            b.openTask(b.tasks[1])
            b.fields[1].stringValue="工作"
            b.fields[2].stringValue=day()
            b.fields[3].stringValue="确认下周待办"
            b.displayIfNeeded()
            b.commit()
            b.toggle("star",b.tasks[0])
            precondition(b.feedback.plays==0)
            b.toggle("done",b.tasks[0])
            b.choose("done")
            precondition(b.count==1 && b.tasks[0].flag("star"))
            b.toggle("done",b.tasks[0]);b.choose("all")
            precondition(b.feedback.plays==1)
            metric("editing")
        }
        let demo=[("给阳台的薄荷浇水","生活"),("预约周六的羽毛球场","运动"),("读完《看不见的城市》","阅读"),("校对产品发布说明","工作")]
        for (i,t) in demo.enumerated() {
            autoreleasepool {precondition(b.persist(["title":t.0,"list":t.1,"star":i==1,"due":i<2 ? day(i) : ""]))}
        }
        b.choose("list","工作")
        precondition(b.newTask().str("list")=="工作" && b.count==2)
        b.choose("all")
        b.setTag(.orange,for:"工作");b.setTag(.green,for:"生活")
        b.setTag(.red,for:"运动");b.setTag(.purple,for:"阅读")
        b.openColors(0)
        let target=b.swatch(.purple)
        b.pickColor(P(x:target.midX,y:target.midY))
        precondition(b.tag(inboxName) == .purple && b.tag("工作") == .orange)
        b.openColors(0)
        b.pickColor(P(x:b.paletteRect.maxX-22,y:b.paletteRect.minY+17))
        precondition(b.tag(inboxName) == .blue && b.listColors[inboxName]==nil)
        b.displayIfNeeded()
        metric("list")
        func capture(_ name:String) {
            autoreleasepool {
                b.displayIfNeeded()
                let bitmap=b.bitmapImageRepForCachingDisplay(in:b.bounds)!
                b.cacheDisplay(in:b.bounds,to:bitmap)
                let dest=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("dist/\(name).png")
                try! bitmap.representation(using:.png,properties:[:])!.write(to:dest)
            }
        }
        let snapshots=CommandLine.arguments.contains("--snapshot")
        func context(_ index:Int) {
            let row=b.rowRect(index)
            let location=b.convert(P(x:row.midX,y:row.midY),to:nil)
            let event=NSEvent.mouseEvent(with:.rightMouseDown,location:location,modifierFlags:[],timestamp:0,
                                        windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            b.rightMouseDown(with:event)
            let panel=b.popup!
            precondition(panel.frame.width<b.w/2 && panel.frame.height<b.h)
            precondition(b.hitTest(P(x:32,y:67))===panel)
            b.displayIfNeeded()
        }
        autoreleasepool {
            precondition(abs(b.fields[0].frame.midY-b.entryRect.midY)<0.6)
            let item=b.tasks[2]
            context(2)
            let menu=b.popup!
            let first=menu.row(0)
            let click=NSEvent.mouseEvent(with:.leftMouseDown,location:menu.convert(P(x:first.midX,y:first.midY),to:nil),
                                        modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,
                                        eventNumber:2,clickCount:1,pressure:1)!
            menu.mouseDown(with:click)
            precondition(b.tasks[0].str("id")==item.str("id") && b.tasks[0].flag("pinned"))
            precondition(b.tasks[0].flag("star")==item.flag("star"))
            context(0)
            if snapshots {capture("TaskMenu")}
            b.popup!.activate(0)
            precondition(!b.tasks.contains(where:{$0.flag("pinned")}))
            b.menuAt(.zero);b.displayIfNeeded()
            if snapshots {capture("MoreMenu")}
            b.popup!.close()
            b.listMenu(P(x:b.targetRect.midX,y:b.targetRect.midY))
            precondition(b.popup!.choices.count==5)
            b.popup!.close()
            let removed=b.tasks[0].str("id")
            context(0);b.popup!.activate(4)
            precondition(b.count==5 && b.toastTimer != nil && b.toastRect.maxY<b.h-30)
            if snapshots {
                capture("Deleted")
                RunLoop.current.run(until:Date().addingTimeInterval(3.8))
                precondition(b.toastTimer==nil && b.undoTask != nil)
            }
            b.undoLast()
            precondition(b.count==6 && b.toastTimer==nil && b.tasks.contains(where:{$0.str("id")==removed}))
            metric("actions")
        }
        if snapshots {
            for theme in Skin.allCases {
                b.useSkin(theme)
                capture(theme == .rose ? "Preview":theme.rawValue)
            }
            b.useSkin(.pine);b.openColors(1);capture("Colors");b.dismissColors()
            b.showSettings();capture("Settings")
            b.settingsClick(P(x:b.upgradeRow.midX,y:b.upgradeRow.midY))
            precondition(b.updateOpen)
            capture("Updates")
            b.updateClick(P(x:b.backRect.midX,y:b.backRect.midY))
            precondition(!b.updateOpen)
            b.leaveSettings();b.openTask(b.tasks[0]);capture("Editor");b.end()
        } else {
            b.start("quick")
            b.fields[0].stringValue="草稿"
            b.start("find");b.end()
            precondition(b.fields[0].stringValue=="草稿")
            b.showSettings()
            precondition(b.hasUpdateDraft)
            b.settingsClick(P(x:b.upgradeRow.midX,y:b.upgradeRow.midY))
            precondition(b.updateOpen)
            b.displayIfNeeded()
            b.updateClick(P(x:b.backRect.midX,y:b.backRect.midY))
            precondition(!b.updateOpen && b.settingsOpen)
            for (i,skin) in Skin.allCases.enumerated() {
                let r=b.themeRect(i)
                b.settingsClick(P(x:r.midX,y:r.midY))
                precondition(b.skin==skin && b.tag("工作") == .orange)
                b.displayIfNeeded()
            }
            for (i,tone) in Chime.allCases.enumerated() {
                let r=b.toneRect(i)
                b.settingsClick(P(x:r.midX,y:r.midY))
                precondition(!b.soundError && b.feedback.selection==tone)
            }
            precondition(b.feedback.plays==4)
            let demoButton=b.previewRect(1)
            b.settingsClick(P(x:demoButton.midX,y:demoButton.midY))
            precondition(b.feedback.selection == .silent && b.feedback.plays==5)
            b.leaveSettings()
            precondition(b.fields[0].stringValue=="草稿" && !b.fields[0].isHidden)
            b.end()
            b.toggle("done",b.tasks[0]);b.choose("done");b.toggle("done",b.tasks[0]);b.choose("all")
            precondition(b.feedback.plays==5)
            metric("themes_chimes")
            for i in 0..<250 {
                autoreleasepool {precondition(call(["cmd":"save","task":["title":"记录 \(i)"]])["error"]==nil)}
            }
            for i in 0..<40 {autoreleasepool {b.offset=i*5;b.load();b.displayIfNeeded()}}
            b.start("find");b.search="记录";b.load(reset:true);precondition(b.count==250);b.end()
            metric("scroll_search")
            precondition(Mirror.merge(root)["error"]==nil)
            precondition(Mirror.merge(root)["error"]==nil)
            metric("folder_merge")
            precondition(footprint(1)>0)
        }
        try? FileManager.default.removeItem(at:root)
        exit(0)
    }
}
probe("before_app")
let application=autoreleasepool {NSApplication.shared}
probe("app")
let delegate=App()
application.setActivationPolicy(.regular)
application.delegate=delegate
application.run()
