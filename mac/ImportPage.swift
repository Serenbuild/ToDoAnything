import AppKit
import UniformTypeIdentifiers

final class ImportPage {
    let url:URL
    var sheet=Sheet(), names=[String](), index=0, mapping=[Int]()
    var batch=MSBatch(), busy=false, finished=false, failure=""
    init(_ url:URL){self.url=url}
    var count:Int {batch.result.num("added")}
}

extension Board {
    func chooseMicrosoftFile() {
        guard importing?.busy != true else {return}
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.commaSeparatedText,.tabSeparatedText,UTType(filenameExtension:"xlsx") ?? .spreadsheet]
        panel.message=tr("选择 Microsoft To Do 导出的 CSV 或 Excel（.xlsx），首行应为列名。","Choose a CSV or Excel (.xlsx) export from Microsoft To Do. The first row holds column names.")
        panel.prompt=tr("预览导入","Preview")
        guard panel.runModal() == .OK,let url=panel.url else {return}
        showSettings()
        let page=ImportPage(url)
        importing=page
        readSheet(page,0)
    }
    func readSheet(_ page:ImportPage,_ index:Int) {
        page.index=index;page.busy=true;page.failure="";page.batch=MSBatch();needsDisplay=true
        DispatchQueue.global(qos:.userInitiated).async {
            let book=Workbook(page.url)
            do {
                try book.read(index)
                let mapping=MSColumn.match(book.sheet.header)
                let batch=try MSBatch.preview(book.sheet,mapping)
                DispatchQueue.main.async {
                    page.names=book.names;page.sheet=book.sheet;page.mapping=mapping
                    page.batch=batch;page.busy=false;self.needsDisplay=true
                }
            } catch {
                DispatchQueue.main.async {
                    page.names=book.names;page.busy=false;page.failure=error.localizedDescription
                    self.needsDisplay=true
                }
            }
        }
    }
    func mapColumn(_ field:Int,_ i:Int) {
        guard let page=importing,!page.busy else {return}
        page.mapping[field]=i;page.busy=true;needsDisplay=true
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let batch=try MSBatch.preview(page.sheet,page.mapping)
                DispatchQueue.main.async {page.batch=batch;page.busy=false;self.needsDisplay=true}
            } catch {
                DispatchQueue.main.async {page.busy=false;page.failure=error.localizedDescription;self.needsDisplay=true}
            }
        }
    }
    func applyMicrosoft() {
        guard let page=importing,!page.busy,!page.finished,page.failure.isEmpty,page.count>0 else {return}
        page.busy=true;needsDisplay=true
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let result=try page.batch.run(true)
                DispatchQueue.main.async {
                    page.batch.result=result;page.batch.data=Data();page.sheet=Sheet()
                    page.finished=true;page.busy=false
                    self.load(reset:true);self.mirror.schedule()
                }
            } catch {
                DispatchQueue.main.async {page.busy=false;page.failure=error.localizedDescription;self.needsDisplay=true}
            }
        }
    }
    func closeImport(){
        guard importing?.busy != true else {return}
        importing=nil;leaveSettings();reclaim_pages()
    }
    var importButton:R {R(x:w-168,y:h-60,width:138,height:36)}
    var sheetButton:R {R(x:side+30,y:118,width:w-side-60,height:30)}
    func mapRect(_ i:Int)->R {
        let width=(w-side-76)/2
        return R(x:side+30+CGFloat(i%2)*(width+16),y:215+CGFloat(i/2)*30,width:width,height:26)
    }
    func importClick(_ p:P) {
        guard let page=importing,!page.busy else {return}
        if backRect.contains(p) || settingsRect.contains(p) {closeImport();return}
        if importButton.contains(p) {
            if page.finished {closeImport()}
            else if !page.failure.isEmpty || page.count==0 {chooseMicrosoftFile()}
            else {applyMicrosoft()}
            return
        }
        if page.finished {
            if p.y>265 && p.y<310 && !page.batch.result.str("backup").isEmpty {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:page.batch.result.str("backup"))])
            }
            return
        }
        if sheetButton.contains(p),page.names.count>1 {
            let choices=page.names.enumerated().map{i,s in Choice(s,"folder",page.index==i ? "✓":""){$0.readSheet(page,i)}}
            present(choices,at:P(x:side+30,y:148),width:260,index:page.index);return
        }
        guard page.failure.isEmpty else {return}
        for i in page.mapping.indices where mapRect(i).contains(p) {
            let r=mapRect(i)
            var choices=[Choice(tr("不导入此列","Skip this column"),"close"){$0.mapColumn(i,-1)}]
            choices+=page.sheet.header.enumerated().map{n,s in
                Choice("\(n+1)   "+s,"import",page.mapping[i]==n ? "✓":""){$0.mapColumn(i,n)}
            }
            present(choices,at:P(x:r.minX+55,y:r.maxY),width:228,index:page.mapping[i]+1)
            return
        }
    }
    func paintImport(_ page:ImportPage,_ c:Ink) {
        let x=side+30, width=w-x-30, mid=(w+side)/2
        let batch=page.batch, stats=batch.result
        pageTitle(page.finished ? tr("导入完成","Import Complete"):tr("导入预览","Import Preview"),x,94,c)
        if page.busy {
            centered(tr("正在处理本地表格…","Reading the local spreadsheet…"),mid,h/2,14,c.quiet,.medium);return
        }
        box(backRect,c.tint,9)
        centered(page.finished ? tr("关闭","Close"):tr("取消","Cancel"),backRect.midX,backRect.midY,13,c.accent,.semibold)
        let sheet=page.names.indices.contains(page.index) ? "   /   "+page.names[page.index] : ""
        label(page.url.lastPathComponent+sheet,x,133,12,c.quiet,.medium,width-95)
        if page.names.count>1 && !page.finished {label(tr("切换工作表  ⌄","Switch sheet  ⌄"),w-30,133,12,c.accent,.medium,95,right:true)}
        var action=tr("重新选择","Choose again")
        if !page.failure.isEmpty {
            centered(tr("未导入任何任务","Nothing was imported"),mid,239,17,c.text,.semibold)
            label(page.failure,x,276,13,c.coral,.regular,width)
        } else {
            let bar=R(x:x,y:154,width:width,height:36)
            box(bar,c.tint,9)
            let totals=[tr("新增","New")+" \(page.count)",tr("已完成","Done")+" \(stats.num("done"))",tr("重复","Duplicate")+" \(stats.num("duplicate"))",tr("异常","Invalid")+" \(batch.invalid)"]
            for (i,s) in totals.enumerated() {
                centered(s,x+width*(CGFloat(i)+0.5)/4,172,12,i==3 && batch.invalid>0 ? c.coral:c.accent,.semibold)
            }
            if page.finished {
                action=tr("完成","Done")
                centered(tr("已新增 \(page.count) 条任务","Tasks added: \(page.count)"),mid,244,18,c.text,.semibold)
                if !stats.str("backup").isEmpty {centered(tr("在访达中查看导入前的备份  ›","Show the pre-import backup in Finder  ›"),mid,286,13,c.accent,.medium)}
                centered(tr("已有任务保持原样，完成的任务可在「已完成」中查看。","Existing tasks are unchanged. Done items are under Completed."),mid,329,12,c.quiet,.regular)
            } else {
                if page.count>0 {action=batch.invalid>0 ? tr("跳过异常并导入","Skip bad rows"):tr("导入 \(page.count) 条","Import \(page.count)")}
                label(batch.warning.isEmpty ? stats.str("sample"):batch.warning,x,202,12,batch.warning.isEmpty ? c.quiet:c.coral,.regular,width)
                for field in MSColumn.allCases {
                    let i=field.rawValue, r=mapRect(i), index=page.mapping[i]
                    let lead:CGFloat=language == .english ? 78:60
                    label(field.label,r.minX,r.midY,12,c.quiet,.medium,lead-3)
                    let cell=R(x:r.minX+lead,y:r.minY,width:r.width-lead,height:r.height)
                    box(cell,c.side,6);box(cell,c.rule,6,stroke:1)
                    label(index<0 ? tr("未映射","Not mapped"):page.sheet.header[index],cell.minX+9,r.midY,12,index<0 ? c.quiet:c.text,.medium,cell.width-34)
                    label("⌄",cell.maxX-18,r.midY-2,13,c.accent)
                }
                label(tr("点击列名调整","Click a column to change"),mapRect(13).minX,mapRect(13).midY,12,c.quiet,.medium)
                let key=batch.fallback>0 ? tr("\(batch.fallback) 条缺少任务 ID，将按内容去重","Rows without a task ID, matched by content: \(batch.fallback)"):tr("按任务 ID 去重，不覆盖已有任务","Matched by task ID. Existing tasks are kept.")
                label(key,x,439,12,c.quiet,.regular,width)
                label(tr("步骤、提醒和附件信息存入备注，不创建通知。","Steps and reminders go to notes. No alerts."),x,h-50,11,c.quiet,.regular,width-147)
                label(mirror.folder==nil ? tr("导入前自动备份，仅保存在本机。","Backed up first. Stays on this Mac."):tr("导入前自动备份，新任务将同步到已选文件夹。","Backed up first. New tasks will sync."),x,h-32,11,c.quiet,.regular,width-147)
            }
        }
        box(importButton,c.accent,9)
        centered(action,importButton.midX,importButton.midY,13,c.onAccent,.semibold)
    }
}
