import AppKit
import CryptoKit
import UniformTypeIdentifiers

enum MSColumn:Int,CaseIterable {
    case title, list, status, importance, due, reminder, created, completed, steps, note, attachments, listID, taskID
    var names:[String] {
        switch self {
        case .title:return ["任务","任务名称","标题","主题","Task","Title","Task Name","Subject"]
        case .list:return ["清单","清单名称","列表","List","List Name","Task List"]
        case .status:return ["状态","完成状态","已完成","Status","Completed","IsCompleted"]
        case .importance:return ["重要性","重要","优先级","Importance","Priority","Starred"]
        case .due:return ["截止时间","截止日期","到期日","到期时间","Due Date","DueDateTime","Due"]
        case .reminder:return ["提醒时间","提醒日期","提醒","Reminder","ReminderDateTime"]
        case .created:return ["创建时间","创建日期","Created","CreatedDateTime","Created Date"]
        case .completed:return ["完成时间","完成日期","CompletedDateTime","Date Completed","Completed Date"]
        case .steps:return ["步骤","子任务","Steps","Checklist","ChecklistItems"]
        case .note:return ["备注","正文","说明","Notes","Note","Body","Description","BodyContent"]
        case .attachments:return ["附件","附件名称","Attachments","Attachment"]
        case .listID:return ["清单ID","List ID","TaskListID"]
        case .taskID:return ["任务ID","Task ID","ID"]
        }
    }
    var label:String {
        language == .chinese ? names[0] : ["Task","List","Status","Importance","Due date","Reminder","Created","Completed","Steps","Notes","Attachments","List ID","Task ID"][rawValue]
    }
    static func key(_ s:String)->String {s.lowercased().filter{$0.isLetter || $0.isNumber}}
    static func match(_ header:[String])->[Int] {
        let normalized=header.map(key)
        return allCases.map{column in
            for name in column.names {if let i=normalized.firstIndex(of:key(name)) {return i}}
            return -1
        }
    }
}

struct MSBatch {
    var data=Data(), invalid=0, fallback=0, warning=""
    var result=Dict()

    // Keep the civil day supplied by the export, even for a timestamp with an offset.
    static func stamp(_ s:String,_ epoch1904:Bool)throws->String {
        if s.isEmpty {return ""}
        if let serial=Double(s),serial>=0,serial<2957000 {
            let offset=epoch1904 ? 24107 : (serial<60 ? 25568:25569)
            if !epoch1904 && Int(serial)==60 {throw SheetError(tr("Excel 日期无效","Invalid Excel date"))}
            var time=time_t((Int(serial)-offset)*86400 + Int((serial-serial.rounded(.down))*86400+0.5))
            var t=tm()
            guard gmtime_r(&time,&t) != nil else {throw SheetError(tr("日期无效","Invalid date"))}
            let day=String(format:"%04d-%02d-%02d",t.tm_year+1900,t.tm_mon+1,t.tm_mday)
            return day+(t.tm_hour+t.tm_min+t.tm_sec==0 ? "" : String(format:" %02d:%02d:%02d",t.tm_hour,t.tm_min,t.tm_sec))
        }
        return s
    }
    static func due(_ s:String)throws->String {
        guard !s.isEmpty else {return ""}
        let date=s.prefix(while:{$0 != "T" && !$0.isWhitespace})
        let fields=date.split(whereSeparator:{"-/.年月日".contains($0)})
        guard fields.count==3,let a=Int(fields[0]),let b=Int(fields[1]),let c=Int(fields[2]) else {
            throw SheetError(tr("截止时间无法识别","Unrecognized due date"))
        }
        let (y,m,d)=fields[0].count==4 ? (a,b,c):(c,a,b)
        guard (1000...9999).contains(y),(1...12).contains(m),(1...31).contains(d) else {throw SheetError(tr("截止日期无效","Invalid due date"))}
        let leap=y%4==0 && (y%100 != 0 || y%400==0)
        guard d<=[31,leap ? 29:28,31,30,31,30,31,31,30,31,30,31][m-1] else {throw SheetError(tr("截止日期无效","Invalid due date"))}
        return String(format:"%04d-%02d-%02d",y,m,d)
    }
    mutating func append(_ row:[String],_ map:[Int],_ epoch:Bool)throws {
        func get(_ field:MSColumn)->String {
            let i=map[field.rawValue]
            return row.indices.contains(i) ? row[i].trimmingCharacters(in:.whitespacesAndNewlines):""
        }
        let title=get(.title),status=get(.status),priority=get(.importance)
        var list=get(.list)
        var identityList=list
        if list.isEmpty {
            let suffix=String(get(.listID).suffix(10))
            list=suffix.isEmpty ? inboxName:tr("清单 ","List ")+suffix
            // Task identity must not depend on the interface language.
            identityList=suffix.isEmpty ? inboxName:"清单 "+suffix
        }
        guard !title.isEmpty,title.utf8.count<=1024,list.utf8.count<=160 else {throw SheetError(tr("任务为空或名称过长","Empty task or name too long"))}
        let done:Bool
        switch MSColumn.key(status) {
        case "":done=status=="✓" || status=="✔" || (!get(.completed).isEmpty && status.isEmpty)
        case "1","true","yes","是","已完成","完成","completed","done":done=true
        case "0","false","no","否","未完成","未开始","待办","进行中","正在进行","已延期","等待其他人","notstarted","inprogress","waitingonothers","deferred","pending","open","incomplete":done=false
        default:throw SheetError(tr("无法识别状态","Unrecognized status"))
        }
        let star:Bool
        switch MSColumn.key(priority) {
        case "high","高","重要","高优先级","高重要性","已标星","true","是","yes","1","2":star=true
        case "","normal","low","低","普通","一般","正常","中","不重要","非重要","否","false","no","0":star=priority=="★" || priority=="⭐"
        default:throw SheetError(tr("无法识别重要性","Unrecognized importance"))
        }
        let stamp=try Self.stamp(get(.due),epoch)
        let due=try Self.due(stamp)
        var notes=[String]()
        if !get(.note).isEmpty {notes.append(get(.note))}
        for field:MSColumn in [.steps,.due,.reminder,.created,.completed,.attachments] {
            var value=get(field)
            if value.isEmpty {continue}
            if field == .due {
                if !stamp.contains("T") && !stamp.contains(" ") {continue}
                value=stamp
            } else if [.created,.completed,.reminder].contains(field) {value=try Self.stamp(value,epoch)}
            notes.append(field.label+"  "+value)
        }
        if ["inprogress","waitingonothers","deferred","进行中","等待其他人","已延期","正在进行"].contains(MSColumn.key(status)) {
            notes.append(tr("状态","Status")+"  "+status)
        }
        if ["low","低"].contains(MSColumn.key(priority)) {notes.append(tr("重要性","Importance")+"  "+priority)}
        let note=notes.joined(separator:"\n")
        guard note.utf8.count<=16384 else {throw SheetError(tr("合并后的备注超过 16 KB","Combined notes exceed 16 KB"))}
        let taskID=get(.taskID)
        if taskID.isEmpty {fallback+=1}
        let identity=taskID.isEmpty ? ["row",identityList,title,due,get(.created),get(.note)] : ["id",taskID]
        let bytes=try JSONEncoder().encode(["Microsoft.ToDo"]+identity)
        let id=SHA256.hash(data:bytes).prefix(16).map{String(format:"%02x",$0)}.joined()
        let task:Dict=["id":id,"title":title,"list":list,"due":due,"note":note,"done":done,"star":star]
        data.append(try JSONSerialization.data(withJSONObject:task))
        data.append(10)
    }
    func run(_ apply:Bool)throws->Dict {
        guard !data.isEmpty else {return [:]}
        let reply=data.withUnsafeBytes{buffer in todo_microsoft(database,buffer.baseAddress,buffer.count,apply ? 1:0)}
        guard let ptr=reply else {throw SheetError(tr("无法访问任务库","Cannot access the task store"))}
        defer {todo_free(ptr)}
        let bytes=Data(bytesNoCopy:ptr,count:strlen(ptr),deallocator:.none)
        guard let summary=try JSONSerialization.jsonObject(with:bytes) as? Dict,summary["error"]==nil else {
            throw SheetError(tr("无法完成校验或备份，请检查磁盘空间并重试。","Check or backup failed. Free some disk space and retry."))
        }
        return summary
    }
    static func preview(_ sheet:Sheet,_ map:[Int])throws->MSBatch {
        var batch=MSBatch()
        if map[0]<0 {batch.warning=tr("请先选择「任务」对应的列。","Choose the column that holds the task first.");return batch}
        let used=map.filter{$0>=0}
        if Set(used).count != used.count {batch.warning=tr("同一列不能重复使用，请重新选择。","A column cannot be used twice. Choose again.");return batch}
        if sheet.rows.isEmpty {batch.warning=tr("表格只有表头，请选择包含任务的数据。","The sheet has only a header row.");return batch}
        for (index,row) in sheet.rows.enumerated() {
            do {try autoreleasepool {try batch.append(row,map,sheet.epoch1904)}}
            catch {
                batch.invalid+=1
                if batch.warning.isEmpty {batch.warning=tr("第 \(index+1) 条数据 · ","Row \(index+1) · ")+error.localizedDescription}
            }
            if batch.data.count>24*1024*1024 {throw SheetError(tr("任务内容过多，请拆分后导入。","Too much content. Split the file and import again."))}
        }
        batch.result=try batch.run(false)
        return batch
    }
}
