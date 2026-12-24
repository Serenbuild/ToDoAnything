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
        panel.message="选择 Microsoft To Do 导出的 CSV 或 Excel（.xlsx），首行应为列名。"
        panel.prompt="预览导入"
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
            var choices=[Choice("不导入此列","close"){$0.mapColumn(i,-1)}]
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
        pageTitle(page.finished ? "导入完成":"导入预览",x,94,c)
        if page.busy {
            centered("正在处理本地表格…",mid,h/2,14,c.quiet,.medium);return
        }
        box(backRect,c.tint,9)
        centered(page.finished ? "关闭":"取消",backRect.midX,backRect.midY,13,c.accent,.semibold)
        let sheet=page.names.indices.contains(page.index) ? "   /   "+page.names[page.index] : ""
        label(page.url.lastPathComponent+sheet,x,133,12,c.quiet,.medium,width-95)
        if page.names.count>1 && !page.finished {label("切换工作表  ⌄",w-30,133,12,c.accent,.medium,95,right:true)}
        var action="重新选择"
        if !page.failure.isEmpty {
            centered("未导入任何任务",mid,239,17,c.text,.semibold)
            label(page.failure,x,276,13,c.coral,.regular,width)
        } else {
            let bar=R(x:x,y:154,width:width,height:36)
            box(bar,c.tint,9)
            let totals=["新增 \(page.count)","已完成 \(stats.num("done"))","重复 \(stats.num("duplicate"))","异常 \(batch.invalid)"]
            for (i,s) in totals.enumerated() {
                centered(s,x+width*(CGFloat(i)+0.5)/4,172,12,i==3 && batch.invalid>0 ? c.coral:c.accent,.semibold)
            }
            if page.finished {
                action="完成"
                centered("已新增 \(page.count) 条任务",mid,244,18,c.text,.semibold)
                if !stats.str("backup").isEmpty {centered("在访达中查看导入前的备份  ›",mid,286,13,c.accent,.medium)}
                centered("已有任务保持原样，完成的任务可在「已完成」中查看。",mid,329,12,c.quiet,.regular)
            } else {
                if page.count>0 {action=batch.invalid>0 ? "跳过异常并导入":"导入 \(page.count) 条"}
                label(batch.warning.isEmpty ? stats.str("sample"):batch.warning,x,202,12,batch.warning.isEmpty ? c.quiet:c.coral,.regular,width)
                for field in MSColumn.allCases {
                    let i=field.rawValue, r=mapRect(i), index=page.mapping[i]
                    label(field.label,r.minX,r.midY,12,c.quiet,.medium,57)
                    let cell=R(x:r.minX+60,y:r.minY,width:r.width-60,height:r.height)
                    box(cell,c.side,6);box(cell,c.rule,6,stroke:1)
                    label(index<0 ? "未映射":page.sheet.header[index],cell.minX+9,r.midY,12,index<0 ? c.quiet:c.text,.medium,cell.width-34)
                    label("⌄",cell.maxX-18,r.midY-2,13,c.accent)
                }
                label("点击列名调整",mapRect(13).minX,mapRect(13).midY,12,c.quiet,.medium)
                let key=batch.fallback>0 ? "\(batch.fallback) 条缺少任务 ID，将按内容去重":"按任务 ID 去重，不覆盖已有任务"
                label(key,x,439,12,c.quiet,.regular,width)
                label("步骤、提醒和附件信息存入备注，不创建通知。",x,h-50,11,c.quiet,.regular,width-147)
                label(mirror.folder==nil ? "导入前自动备份，仅保存在本机。":"导入前自动备份，新任务将同步到已选文件夹。",x,h-32,11,c.quiet,.regular,width-147)
            }
        }
        box(importButton,c.accent,9)
        centered(action,importButton.midX,importButton.midY,13,c.onAccent,.semibold)
    }
}
