import AppKit

func probe(_ stage:String) {
    if measuring { print("\(stage) current_bytes=\(footprint(0)) peak_bytes=\(footprint(1))"); fflush(stdout) }
}

final class App: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var board: Board!
    func applicationDidFinishLaunching(_ notification:Notification) {
        probe("app_ready")
        NSWindow.allowsAutomaticWindowTabbing=false
        do {try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])}
        catch {NSAlert(error:error).runModal();NSApp.terminate(nil);return}
        let menu=NSMenu()
        let app=NSMenu()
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
        let rect=R(x:0,y:0,width:744,height:524)
        window=NSWindow(contentRect:rect,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.minSize=NSSize(width:620,height:490)
        window.title="ToDoAnything"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent=true
        window.isReleasedWhenClosed=false
        window.isRestorable=false
        probe("window")
        board=Board(frame:rect)
        window.contentView=board
        board.mirror.changed = { [weak self] in self?.board.load() }
        board.load()
        probe("loaded")
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(board)
        probe("visible")
        NSApp.activate(ignoringOtherApps:true)
        NotificationCenter.default.addObserver(self,selector:#selector(dayChanged),name:.NSCalendarDayChanged,object:nil)
        if measuring {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45){self.exercise()}
        } else if let path=UserDefaults.standard.string(forKey:"syncDirectory") {
            board.mirror.connect(URL(fileURLWithPath:path))
        }
    }
    @objc func dayChanged(){board.load()}
    func applicationDidBecomeActive(_ notification:Notification) {
        guard board != nil else {return}
        board.load()
        board.mirror.schedule()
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
        if CommandLine.arguments.contains("--profile") {
            print("profile ready")
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline:.now()+8) {try? FileManager.default.removeItem(at:root);exit(0)}
            return
        }
        autoreleasepool {
            b.start("quick")
            b.fields[0].stringValue="整理本周会议纪要"
            b.commit();b.end()
            precondition(b.count==1)
            b.openTask(b.tasks[0])
            b.fields[1].stringValue="工作"
            b.fields[2].stringValue=day()
            b.fields[3].stringValue="确认下周待办"
            b.displayIfNeeded()
            b.commit()
            b.toggle("star",b.tasks[0])
            b.toggle("done",b.tasks[0])
            b.choose("done")
            precondition(b.count==1 && b.tasks[0].flag("star"))
            b.toggle("done",b.tasks[0]);b.choose("all")
            metric("editing")
        }
        let demo=[("给阳台的薄荷浇水","生活"),("预约周六的羽毛球场","运动"),("读完《看不见的城市》","阅读"),("校对产品发布说明","工作"),("整理旅行照片","生活")]
        for (i,t) in demo.enumerated() {
            autoreleasepool {precondition(b.persist(["title":t.0,"list":t.1,"star":i==1,"due":i<2 ? day(i) : ""]))}
        }
        b.displayIfNeeded()
        metric("list")
        if CommandLine.arguments.contains("--snapshot") {
            if let bitmap=b.bitmapImageRepForCachingDisplay(in:b.bounds) {
                b.cacheDisplay(in:b.bounds,to:bitmap)
                try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("dist/Preview.png"))
            }
        } else {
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
let application=NSApplication.shared
probe("app")
let delegate=App()
application.setActivationPolicy(.regular)
application.delegate=delegate
application.run()
