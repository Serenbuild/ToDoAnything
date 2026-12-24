import Foundation
import CoreFoundation

struct SheetError:LocalizedError {
    let text:String
    init(_ text:String){self.text=text}
    var errorDescription:String? {text}
}

struct Sheet {
    var header=[String]()
    var rows=[[String]]()
    var epoch1904=false
    private var cells=0
    mutating func append(_ values:[String]) throws {
        guard values.contains(where:{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}) else {return}
        cells+=values.count
        guard values.count<=128,rows.count<25000,cells<=400000 else {
            throw SheetError(tr("表格过大，请分成多个文件，每份不超过 25,000 条任务。","Too large. Split into files of at most 25,000 tasks."))
        }
        if header.isEmpty {header=values;return}
        if values.dropFirst(header.count).contains(where:{!$0.isEmpty}) {
            throw SheetError(tr("有数据超出表头，请检查分隔符和列数。","Data extends past the header. Check delimiter and columns."))
        }
        rows.append(values)
    }

    // Excel exports can contain a BOM, embedded CRLF, quoted commas and escaped quotes.
    static func csv(_ data:Data)throws->Sheet {
        let encoding=String.Encoding(rawValue:CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        let utf16=data.starts(with:[255,254]) || data.starts(with:[254,255])
        guard var text=utf16 ? String(data:data,encoding:.utf16) :
                (String(data:data,encoding:.utf8) ?? String(data:data,encoding:encoding)) else {
            throw SheetError(tr("无法识别编码，请另存为 CSV UTF-8。","Unknown encoding. Save as CSV UTF-8."))
        }
        if text.first=="\u{feff}" {text.removeFirst()}
        let first=text.prefix(while:{!$0.isNewline})
        let separators:[Character]=[",","\t",";"]
        let sep=separators.max{a,b in first.filter{$0==a}.count < first.filter{$0==b}.count}!
        if first.lowercased()=="sep=\(sep)" {text=String(text.dropFirst(first.count+1))}
        var sheet=Sheet(), row=[String](), cell=""
        var quoted=false, closed=false
        func finish()throws {
            row.append(cell)
            try sheet.append(row)
            row=[];cell="";closed=false
        }
        for c in text {
            if quoted {
                if c=="\"" {quoted=false;closed=true} else {cell.append(c)}
            } else if c=="\"" && (closed || cell.isEmpty) {
                if closed {cell.append("\"")}
                quoted=true;closed=false
            } else if c==sep {
                row.append(cell);cell="";closed=false
                guard row.count<=128 else {throw SheetError(tr("列数过多，请检查 CSV 分隔符。","Too many columns. Check the CSV delimiter."))}
            } else if c.isNewline {
                try finish()
            } else if !closed {cell.append(c)}
            else if !c.isWhitespace {throw SheetError(tr("CSV 引号后存在多余内容，请检查表格。","Extra text after a CSV quote. Check the file."))}
        }
        guard !quoted else {throw SheetError(tr("CSV 引号不完整，请重新导出。","Unclosed CSV quote. Export again."))}
        try finish()
        return sheet
    }
}

// Only read the workbook metadata, shared strings and selected sheet. No extraction,
// evaluation of formulas or macros, fetching links, or use of archive paths on disk.
final class Workbook:NSObject,XMLParserDelegate {
    let url:URL
    var names=[String]()
    var sheet:Sheet = Sheet()
    private var links=[String:String](), keys=[String](), shared=[String]()
    private var kind="", content=""
    private var row=[String](), column=0, reading=false
    private var issue:Error?
    private var bytes=0
    init(_ url:URL){self.url=url}
    func read(_ index:Int=0)throws {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey])
        guard info.isRegularFile==true,let size=info.fileSize,size>0,size<=16*1024*1024 else {
            throw SheetError(tr("请选择非空的 CSV 或 XLSX 文件，最大 16 MB。","Choose a non-empty CSV or XLSX file, 16 MB at most."))
        }
        if url.pathExtension.lowercased()=="xlsx" {
            try parse("xl/workbook.xml")
            try parse("xl/_rels/workbook.xml.rels")
            guard keys.indices.contains(index),let target=links[keys[index]] else {
                throw SheetError(tr("没有可读的工作表，请另存为 CSV。","No readable worksheet. Save as CSV."))
            }
            try parse("xl/sharedStrings.xml",optional:true)
            try parse(target)
        } else {
            sheet=try Sheet.csv(Data(contentsOf:url,options:.mappedIfSafe))
        }
        guard !sheet.header.isEmpty else {throw SheetError(tr("表格为空，请选择包含任务的工作表。","Empty sheet. Choose one that contains tasks."))}
    }
    private func parse(_ path:String,optional:Bool=false)throws {
        let p=Process(), pipe=Pipe()
        p.executableURL=URL(fileURLWithPath:"/usr/bin/unzip")
        p.arguments=["-p",url.path,path]
        p.environment=["LANG":"C"]
        p.standardOutput=pipe;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
        try p.run()
        let reader=pipe.fileHandleForReading
        defer {try? reader.close();if p.isRunning {p.terminate()};p.waitUntilExit()}
        var data=Data()
        while let chunk=try reader.read(upToCount:65536),!chunk.isEmpty {
            bytes+=chunk.count
            guard bytes<=32*1024*1024 else {throw SheetError(tr("工作表解压后过大，请拆分或另存为 CSV。","Worksheet too large. Split it or save as CSV."))}
            data.append(chunk)
        }
        p.waitUntilExit()
        if optional && p.terminationStatus==11 && data.isEmpty {return}
        guard p.terminationStatus==0,!data.contains(0),data.range(of:Data("<!DOCTYPE".utf8))==nil else {
            throw SheetError(tr("无法读取工作簿，请取消文件加密或另存为 CSV。","Cannot read the workbook. Remove encryption or save as CSV."))
        }
        let parser=XMLParser(data:data)
        parser.shouldResolveExternalEntities=false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate=self
        if !parser.parse() {throw issue ?? SheetError(tr("工作表格式无效，请检查文件。","Invalid worksheet. Check the file."))}
    }
    func parser(_ parser:XMLParser,didStartElement element:String,namespaceURI:String?,
                qualifiedName:String?,attributes a:[String:String]=[:]) {
        switch element {
        case "workbookPr": sheet.epoch1904=["1","true"].contains(a["date1904"] ?? "")
        case "sheet":
            if let key=a["r:id"],let label=a["name"] {keys.append(key);names.append(label)}
        case "Relationship":
            if let key=a["Id"],var path=a["Target"] {
                if path.hasPrefix("/xl/") {path.removeFirst()} else {path="xl/"+path}
                if path.range(of:#"^xl/worksheets/[a-zA-Z0-9_-]+\.xml$"#,options:.regularExpression) != nil {
                    links[key]=path
                }
            }
        case "row":row=[]
        case "c":
            content="";kind=a["t"] ?? ""
            column=0
            for byte in (a["r"] ?? "").utf8.prefix(4) where byte>=65 && byte<=90 {
                column=column*26+Int(byte)-64
            }
            column=column==0 ? row.count:column-1
        case "si":content=""
        case "v","t":reading=true
        default:break
        }
    }
    func parser(_ parser:XMLParser,foundCharacters text:String) {if reading {content+=text}}
    func parser(_ parser:XMLParser,didEndElement element:String,namespaceURI:String?,qualifiedName:String?) {
        do {
            switch element {
            case "v","t":reading=false
            case "si":
                guard shared.count<400000 else {throw SheetError(tr("共享文本过多，请拆分文件。","Too much shared text. Split the file."))}
                shared.append(content)
            case "c":
                if kind=="s" {
                    guard let i=Int(content),shared.indices.contains(i) else {throw SheetError(tr("单元格文本索引无效。","Invalid cell text index."))}
                    content=shared[i]
                }
                if kind=="e" {throw SheetError(tr("表格中存在 Excel 错误值，请先修正。","The sheet has Excel error values. Fix them first."))}
                if content.isEmpty {return}
                guard column<128,column>=row.count else {throw SheetError(tr("工作表列号无效或超过 128 列。","Invalid column number or more than 128 columns."))}
                row+=Array(repeating:"",count:column-row.count);row.append(content)
            case "row":try sheet.append(row)
            default:break
            }
        } catch {issue=error;parser.abortParsing()}
    }
}
