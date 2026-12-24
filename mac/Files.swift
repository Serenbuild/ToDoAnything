import AppKit

extension Board {
    @objc func detail(){ start("edit",newTask()) }
    @objc func folderAction(){ start("folder") }
    @objc func undoLast(){if let t=undoTask,persist(t){undoTask=nil;message=""}}
    @objc func reveal(){if let folder=mirror.folder {NSWorkspace.shared.open(folder)}}
    @objc func disable(){mirror.connect(nil)}
    @objc func syncNow(){
        if !mirror.lastError.isEmpty {notice("上次同步未完成",mirror.lastError)}
        mirror.run()
    }
    func notice(_ title:String,_ body:String) {
        let alert=NSAlert();alert.messageText=title;alert.informativeText=body
        alert.addButton(withTitle:"好");alert.runModal()
    }
    @objc func enable(){
        let panel=NSOpenPanel()
        panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true
        panel.prompt="启用同步"
        panel.message="选择个人 iCloud Drive 或其他私有文件夹。应用会在其中创建 ToDoAnything Sync，并双向合并全部任务。其他 Mac 请选择同一位置。"
        guard panel.runModal() == .OK, let folder=panel.url else {return}
        let sub=folder.lastPathComponent=="ToDoAnything Sync" ? folder : folder.appendingPathComponent("ToDoAnything Sync")
        do {
            try FileManager.default.createDirectory(at:sub,withIntermediateDirectories:true)
            mirror.connect(sub)
        }catch{notice("无法启用同步",error.localizedDescription)}
    }
    @objc func backup(){
        let panel=NSSavePanel()
        panel.nameFieldStringValue="ToDoAnything-\(day()).todoarchive"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        let result=call(["cmd":"export","path":url.path])
        if !result.str("error").isEmpty {notice("备份未完成",result.str("error"))}
        else {NSWorkspace.shared.activateFileViewerSelecting([url])}
    }
    @objc func restore(){
        let panel=NSOpenPanel()
        panel.message="选择 ToDoAnything 备份。已删除的任务会恢复，同一任务保留较新版本。"
        panel.prompt="合并"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        let result=call(["cmd":"import","path":url.path])
        if !result.str("error").isEmpty {notice("未合并",result.str("error"));return}
        end();load(reset:true);mirror.schedule()
        notice("已合并 \(result.num("changed")) 项","原有的其他任务已保留。")
    }
}
