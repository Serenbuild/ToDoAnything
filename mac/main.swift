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
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let info = try root.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey])
            guard info.isDirectory == true, info.isSymbolicLink != true else { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:root.path)
        }
        catch {NSAlert(error:error).runModal();NSApp.terminate(nil);return}
        buildMenu()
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
            // The snapshot harness pumps the run loop while import jobs return to the main queue.
            // Start it outside a main-queue work item so that queue can be drained.
            Timer.scheduledTimer(withTimeInterval:0.45,repeats:false){_ in self.exercise()}
        } else if let path=UserDefaults.standard.string(forKey:"syncDirectory") {
            board.mirror.connect(URL(fileURLWithPath:path))
        }
    }
    func buildMenu() {
        let menu=NSMenu()
        let app=NSMenu()
        let settings=app.addItem(withTitle:tr("设置…","Settings…"),action:#selector(App.preferences),keyEquivalent:",")
        settings.target=self
        app.addItem(withTitle:tr("检查更新…","Check for Updates…"),action:#selector(App.upgrade),keyEquivalent:"").target=self
        app.addItem(.separator())
        app.addItem(withTitle:tr("隐藏 ToDoAnything","Hide ToDoAnything"),action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:tr("退出 ToDoAnything","Quit ToDoAnything"),action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let appItem=NSMenuItem();menu.addItem(appItem);appItem.submenu=app
        let edit=NSMenu(title:tr("编辑","Edit"))
        for (name,action,key) in [(tr("撤销","Undo"),"undo:","z"),(tr("剪切","Cut"),"cut:","x"),(tr("复制","Copy"),"copy:","c"),(tr("粘贴","Paste"),"paste:","v"),(tr("全选","Select All"),"selectAll:","a")] {
            edit.addItem(withTitle:name,action:Selector(action),keyEquivalent:key)
        }
        let editItem=NSMenuItem();menu.addItem(editItem);editItem.submenu=edit
        NSApp.mainMenu=menu
    }
    @objc func upgrade(){board.checkUpdates()}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if board?.importing?.busy==true {return .terminateCancel}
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
        let work=tr("工作","Work"), life=tr("生活","Home"), sport=tr("运动","Sports"), reading=tr("阅读","Reading")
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
            enter(tr("整理本周会议纪要","Write up the meeting notes"))
            precondition(b.count==1 && b.inboxCount==1)
            enter(tr("整理旅行照片","Sort travel photos"))
            precondition(b.count==2 && b.inboxCount==2 && b.tasks[0].str("list")==inboxName)
            b.choose("list",inboxName)
            precondition(b.count==2)
            let destination=work
            b.choose("today");b.fillList(destination)
            precondition(b.newTask().str("due")==day() && b.targetName==work)
            b.choose("star");b.fillList(destination)
            precondition(b.newTask().flag("star") && b.targetName==work)
            b.choose("all")
            precondition(b.targetName==inboxName)
            b.openTask(b.tasks[1])
            b.fields[1].stringValue=work
            b.fields[2].stringValue=day()
            b.fields[3].stringValue=tr("确认下周待办","Check next week's list")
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
        let demo=[(tr("给阳台的薄荷浇水","Water the balcony mint"),life),(tr("预约周六的羽毛球场","Book a court for Saturday"),sport),
                  (tr("读完《看不见的城市》","Finish “Invisible Cities”"),reading),(tr("校对产品发布说明","Proofread the release notes"),work)]
        for (i,t) in demo.enumerated() {
            autoreleasepool {precondition(b.persist(["title":t.0,"list":t.1,"star":i==1,"due":i<2 ? day(i) : ""]))}
        }
        b.choose("list",work)
        precondition(b.newTask().str("list")==work && b.count==2)
        b.choose("all")
        b.setTag(.orange,for:work);b.setTag(.green,for:life)
        b.setTag(.red,for:sport);b.setTag(.purple,for:reading)
        b.openColors(0)
        let target=b.swatch(.purple)
        b.pickColor(P(x:target.midX,y:target.midY))
        precondition(b.tag(inboxName) == .purple && b.tag(work) == .orange)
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
                let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(language == .english ? "dist/en":"dist")
                try! FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                let dest=folder.appendingPathComponent("\(name).png")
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
            precondition(b.entryRect.minY>b.rowRect(b.rows-1).maxY && b.entryRect.maxY==b.h-25)
            precondition(b.toastRect.maxY<b.entryRect.minY)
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
            precondition(b.popup!.choices.count==5 && b.popup!.frame.maxY<=b.entryRect.minY)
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
            let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("build")
            let excel=Workbook(folder.appendingPathComponent("import.xlsx"))
            try! excel.read()
            let excelBatch=try! MSBatch.preview(excel.sheet,MSColumn.match(excel.sheet.header))
            precondition(excelBatch.result.num("added")==3 && String(decoding:excelBatch.data,as:UTF8.self).contains("2024-01-01"))
            let multi=Workbook(folder.deletingLastPathComponent().appendingPathComponent("tests/multisheet.xlsx"))
            try! multi.read(1)
            let second=try! MSBatch.preview(multi.sheet,MSColumn.match(multi.sheet.header))
            precondition(multi.names==["说明","任务明细"] && second.result.num("added")==3)
            precondition(String(decoding:second.data,as:UTF8.self).contains("2026-12-25 13:30:00"))
            print("Import checks passed: two Excel formats and selected worksheet");fflush(stdout)
            let page=ImportPage(folder.appendingPathComponent("Microsoft To Do.csv"))
            func waitForImport(){
                let deadline=Date().addingTimeInterval(15)
                while page.busy && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.025))}
                print("Import preview",page.busy,page.count,page.batch.invalid,page.failure);fflush(stdout)
                precondition(!page.busy && page.failure.isEmpty,page.failure)
            }
            b.showSettings();b.importing=page;b.readSheet(page,0);waitForImport()
            precondition(page.mapping.allSatisfy{$0>=0} && page.count==3 && page.batch.invalid==0)
            precondition(page.batch.result.num("done")==1 && page.batch.result.num("duplicate")==1 && b.count==6)
            capture("Import")
            b.mapColumn(0,-1);waitForImport();precondition(page.count==0)
            b.mapColumn(0,1);waitForImport();precondition(page.count==3)
            b.applyMicrosoft();waitForImport()
            precondition(page.finished && b.count==8 && b.counts[3]==1)
            precondition(FileManager.default.fileExists(atPath:page.batch.result.str("backup")))
            let task=b.tasks.first{$0.str("title")==tr("确认下周会议安排","Confirm next week's meeting")}!
            precondition(task.str("list")==work && task.flag("star") && task.str("due")=="2026-12-25")
            precondition(task.str("note").contains(tr("议程, \"一月\"\n第二行","Agenda, \"January\"\nSecond line")) && task.str("note").contains(tr("计划.pdf","plan.pdf")))
            let repeated=try! excelBatch.run(true)
            precondition(repeated.num("added")==0 && repeated.num("duplicate")==3)
            b.closeImport()
            let bad=try! Sheet.csv(Data("Title,Due Date\nBad,2025-02-29".utf8))
            let invalid=try! MSBatch.preview(bad,MSColumn.match(bad.header))
            precondition(invalid.invalid==1 && invalid.result.num("added")==0)
            print("Import checks passed: CSV, XLSX, column mapping, preview, invalid dates, backup, deduplication and notes")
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
                precondition(b.skin==skin && b.tag(work) == .orange)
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
            // Switching relabels the interface and never rewrites what is stored.
            b.choose("list",inboxName)
            let inbox=b.tasks[0].str("id")
            b.openTask(b.tasks[0])
            b.showSettings()
            func pick(_ value:Language) {
                let r=b.languageRect(Language.allCases.firstIndex(of:value)!)
                b.settingsClick(P(x:r.midX,y:r.midY))
                precondition(language==value && NSApp.mainMenu!.items[1].submenu!.title==tr("编辑","Edit"))
                b.displayIfNeeded()
            }
            pick(.english)
            precondition(b.mirror.status=="This Mac only" && b.names[0]=="All Tasks")
            b.leaveSettings()
            precondition(b.fields[1].stringValue=="Inbox")
            b.commit()
            b.choose("list",inboxName)
            precondition(b.tasks.contains{$0.str("id")==inbox && $0.str("list")==inboxName})
            b.openTask(b.tasks[0]);b.fields[1].stringValue="Inbox";b.commit()
            precondition(!(call(["cmd":"listNames"])["names"] as! [String]).contains("Inbox"))
            precondition(call(["cmd":"nope"])["error"] as? String=="Unknown operation")
            b.showSettings();pick(.chinese);b.leaveSettings()
            precondition(b.mirror.status=="仅此 Mac")
            b.choose("all")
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
