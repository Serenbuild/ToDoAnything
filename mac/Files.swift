import AppKit

extension Board {
    @objc func detail(){ start("edit",newTask()) }
    @objc func folderAction(){ start("folder") }
    @objc func undoLast(){if let t=undoTask,persist(t){undoTask=nil;message=""}}
    @objc func reveal(){if let folder=mirror.folder {NSWorkspace.shared.open(folder)}}
    @objc func disable(){mirror.connect(nil)}
    @objc func syncNow(){
        if !mirror.lastError.isEmpty {notice(tr("上次同步未完成","The last sync did not finish"),mirror.lastError)}
        mirror.run()
    }
    func notice(_ title:String,_ body:String) {
        let alert=NSAlert();alert.messageText=title;alert.informativeText=body
        alert.addButton(withTitle:tr("好","OK"));alert.runModal()
    }
    @objc func enable(){
        let panel=NSOpenPanel()
        panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true
        panel.prompt=tr("启用同步","Turn On Sync")
        panel.message=tr("选择个人 iCloud Drive 或其他私有文件夹。应用会在其中创建 ToDoAnything Sync，并双向合并全部任务。其他 Mac 请选择同一位置。","Choose iCloud Drive or another private folder. The app creates ToDoAnything Sync there and merges all tasks both ways. Pick the same place on your other Macs.")
        guard panel.runModal() == .OK, let folder=panel.url else {return}
        let sub=folder.lastPathComponent=="ToDoAnything Sync" ? folder : folder.appendingPathComponent("ToDoAnything Sync")
        do {
            try FileManager.default.createDirectory(at:sub,withIntermediateDirectories:true)
            mirror.connect(sub)
        }catch{notice(tr("无法启用同步","Cannot turn on sync"),error.localizedDescription)}
    }
    @objc func backup(){
        let panel=NSSavePanel()
        panel.nameFieldStringValue="ToDoAnything-\(day()).todoarchive"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        let result=call(["cmd":"export","path":url.path])
        if !result.str("error").isEmpty {notice(tr("备份未完成","Backup failed"),result.str("error"))}
        else {NSWorkspace.shared.activateFileViewerSelecting([url])}
    }
    @objc func restore(){
        let panel=NSOpenPanel()
        panel.message=tr("选择 ToDoAnything 备份。已删除的任务会恢复，同一任务保留较新版本。","Choose a ToDoAnything backup. Deleted tasks return and the newer version of each task wins.")
        panel.prompt=tr("合并","Merge")
        guard panel.runModal() == .OK,let url=panel.url else {return}
        let result=call(["cmd":"import","path":url.path])
        if !result.str("error").isEmpty {notice(tr("未合并","Not merged"),result.str("error"));return}
        end();load(reset:true);mirror.schedule()
        notice(tr("已合并 \(result.num("changed")) 项","Items merged: \(result.num("changed"))"),tr("原有的其他任务已保留。","Your other tasks were kept."))
    }
}
