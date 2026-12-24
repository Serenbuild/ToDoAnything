import Foundation
import CryptoKit

struct UpdateIssue:LocalizedError {
    let message:String
    init(_ value:String) { message=value }
    var errorDescription:String? {message}
}

struct AppVersion:Comparable,CustomStringConvertible {
    let parts:[Int]
    init?(_ source:String) {
        let fields=source.split(separator:".",omittingEmptySubsequences:false)
        guard fields.count==3 else {return nil}
        let numbers=fields.compactMap {Int($0)}
        guard numbers.count==3, numbers.allSatisfy({$0>=0}),
              numbers.map({String($0)}).joined(separator:".")==source else {return nil}
        parts=numbers
    }
    static func <(a:Self,b:Self)->Bool {a.parts.lexicographicallyPrecedes(b.parts)}
    var description:String {parts.map(String.init).joined(separator:".")}
}

struct UpdateAsset {
    let version:AppVersion, id:Int, size:Int, digest:String, preview:Bool
    static let maxBytes=64*1024*1024
    static func checksum(_ text:String)->String? {
        let clean=text.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard clean.utf8.count==64,clean.utf8.allSatisfy({(48...57).contains($0) || (97...102).contains($0)}) else {return nil}
        return clean
    }
    static func latest(_ data:Data,after current:AppVersion)throws->UpdateAsset? {
        struct Release:Decodable {
            struct File:Decodable {let name:String,id:Int,size:Int,state:String,digest:String?}
            let draft:Bool,tag_name:String,prerelease:Bool,assets:[File]
        }
        let releases=try JSONDecoder().decode([Release].self,from:data)
        var best:UpdateAsset?
        var newer=false
        for release in releases where !release.draft {
            var tag=release.tag_name
            if tag.hasPrefix("v"){tag.removeFirst()}
            if tag.hasSuffix("-preview"){tag.removeLast(8)}
            guard let v=AppVersion(tag),v>current else {continue}
            newer=true
            let names=["ToDoAnything-\(v)-arm64.dmg","ToDoAnything-\(v)-preview-arm64.dmg"]
            guard let file=release.assets.first(where:{names.contains($0.name) && $0.state=="uploaded"}),
                  file.id>0,file.size>0,file.size<=maxBytes,
                  let hash=file.digest,hash.hasPrefix("sha256:"),
                  let digest=checksum(String(hash.dropFirst(7))) else {continue}
            if best==nil || best!.version<v {
                best=UpdateAsset(version:v,id:file.id,size:file.size,digest:digest,
                    preview:release.prerelease || release.tag_name.hasSuffix("-preview") || file.name.hasSuffix("-preview-arm64.dmg"))
            }
        }
        if newer && best==nil {throw UpdateIssue(tr("新版缺少可校验的 Apple Silicon 安装包。","The new release has no verifiable Apple Silicon package."))}
        return best
    }
}

final class UpdateJob {
    private let lock=NSLock()
    private var stopped=false
    private var running:Process?
    private let fm=FileManager.default
    func cancel() {
        lock.lock();defer {lock.unlock()}
        stopped=true
        if let task=running,task.isRunning {task.terminate()}
    }
    func check()throws {
        lock.lock();defer {lock.unlock()}
        if stopped {throw UpdateIssue(tr("已取消更新。","Update cancelled."))}
    }
    // All executable paths and API routes are fixed by this app. No shell or access tokens in arguments.
    @discardableResult
    func run(_ path:String,_ args:[String],to output:URL?=nil,limit:Int=0,
             failure:String=tr("更新操作未完成。","The update did not finish."),cleanup:Bool=false)throws->Int32 {
        let p=Process()
        p.executableURL=URL(fileURLWithPath:path)
        p.arguments=args
        p.currentDirectoryURL=URL(fileURLWithPath:"/")
        p.standardInput=FileHandle.nullDevice
        p.standardError=FileHandle.nullDevice
        p.standardOutput=FileHandle.nullDevice
        var handle:FileHandle?
        if let url=output {
            guard fm.createFile(atPath:url.path,contents:nil,attributes:[.posixPermissions:0o600]) else {throw UpdateIssue(tr("无法创建临时文件。","Could not create a temporary file."))}
            handle=try FileHandle(forWritingTo:url)
            p.standardOutput=handle
        }
        defer {try? handle?.close()}
        if !cleanup {try check()}
        try p.run()
        lock.lock()
        if !cleanup {running=p}
        lock.unlock()
        defer {lock.lock();running=nil;lock.unlock()}
        let deadline=ProcessInfo.processInfo.systemUptime+(cleanup ? 12:90)
        var aborted=false
        while p.isRunning {
            let size=output.flatMap{(try? fm.attributesOfItem(atPath:$0.path)[.size]) as? NSNumber}?.intValue ?? 0
            lock.lock();let cancelled=stopped && !cleanup;lock.unlock()
            if cancelled || (limit>0 && size>limit) || ProcessInfo.processInfo.systemUptime>deadline {
                p.terminate();aborted=true;break
            }
            Thread.sleep(forTimeInterval:0.04)
        }
        p.waitUntilExit()
        if !cleanup {try check()}
        guard !aborted,p.terminationStatus==0 else {throw UpdateIssue(failure)}
        return p.terminationStatus
    }
    #if UPDATE_TESTS
    var response:((String,String,URL)throws->Void)?
    #endif
    func fetch(asset:UpdateAsset?,to url:URL)throws {
        let base="repos/Serenbuild/ToDoAnything/releases"
        let route=asset.map{"\(base)/assets/\($0.id)"} ?? "\(base)?per_page=30"
        let accept=asset==nil ? "application/vnd.github+json":"application/octet-stream"
        let limit=asset?.size ?? 4*1024*1024
        try check()
        #if UPDATE_TESTS
        guard let response=response else {fatalError("Missing GitHub fixture")}
        try response(route,accept,url)
        #else
        let failure=tr("无法访问发布页。请检查网络或 GitHub CLI 的仓库访问权限。","Cannot reach releases. Check the network or GitHub CLI access.")
        let cli=["/opt/homebrew/bin/gh","/usr/local/bin/gh"].first(where:{fm.isExecutableFile(atPath:$0)})
        if let gh=cli {
            try run(gh,["api","--hostname","github.com","-H","Accept: "+accept,route],to:url,limit:limit,failure:failure)
        } else {
            try run("/usr/bin/curl",["--disable","--fail","--silent","--location","--proto","=https",
                "--proto-redir","=https","--max-redirs","4","--max-time","75","--max-filesize",String(limit),
                "-H","Accept: "+accept,"https://api.github.com/"+route],to:url,limit:limit,failure:failure)
        }
        #endif
        try check()
        let size=try length(url)
        guard size>0,size<=limit,asset==nil || size==limit else {throw UpdateIssue(tr("下载不完整，请重试。","Incomplete download. Try again."))}
    }
    func latest(after current:AppVersion)throws->(Bool,UpdateAsset?) {
        let directory=try scratch(in:fm.temporaryDirectory)
        defer {try? fm.removeItem(at:directory)}
        let url=directory.appendingPathComponent("releases.json")
        try fetch(asset:nil,to:url)
        let data=try Data(contentsOf:url)
        let result=try UpdateAsset.latest(data,after:current)
        let empty=result==nil && ((try? JSONSerialization.jsonObject(with:data)) as? [Any])?.isEmpty==true
        return (empty,result)
    }
    func scratch(in parent:URL)throws->URL {
        let url=parent.appendingPathComponent(".ToDoAnything-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:url,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        return url
    }
    func length(_ url:URL)throws->Int {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,let n=info.fileSize,n>0,n<=UpdateAsset.maxBytes
            else {throw UpdateIssue(tr("请选择有效的 ToDoAnything 安装包（不超过 64 MB）。","Choose a valid ToDoAnything package (64 MB at most)."))}
        return n
    }
    func digest(_ url:URL)throws->String {
        _=try length(url)
        let file=try FileHandle(forReadingFrom:url)
        defer {try? file.close()}
        var hash=SHA256()
        while let chunk=try file.read(upToCount:65536),!chunk.isEmpty {
            try check()
            hash.update(data:chunk)
        }
        return hash.finalize().map{String(format:"%02x",$0)}.joined()
    }
}
