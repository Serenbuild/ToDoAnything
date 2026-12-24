import AppKit
import Security

struct UpdateBundle {
    let version:AppVersion
    let build:Int
    init(_ url:URL)throws {
        let plist=url.appendingPathComponent("Contents/Info.plist")
        let info=try PropertyListSerialization.propertyList(from:Data(contentsOf:plist),format:nil) as? [String:Any]
        guard info?["CFBundleIdentifier"] as? String=="com.serenbuild.ToDoAnything",
              info?["CFBundleExecutable"] as? String=="ToDoAnything",
              info?["CFBundlePackageType"] as? String=="APPL",
              let v=AppVersion(info?["CFBundleShortVersionString"] as? String ?? ""),
              let n=Int(info?["CFBundleVersion"] as? String ?? ""),n>0 else {
            throw UpdateIssue(tr("应用标识或版本无效，已停止更新。","Invalid app identity or version. Update stopped."))
        }
        if let min=info?["LSMinimumSystemVersion"] as? String {
            let numbers=min.split(separator:".").compactMap{Int($0)}
            guard !numbers.isEmpty,numbers.count<=3 else {throw UpdateIssue(tr("无法识别系统要求。","Unrecognized system requirement."))}
            let os=numbers+[0,0]
            guard ProcessInfo.processInfo.isOperatingSystemAtLeast(
                OperatingSystemVersion(majorVersion:os[0],minorVersion:os[1],patchVersion:os[2])) else {
                throw UpdateIssue(tr("此更新需要 macOS \(min) 或更高版本。","This update needs macOS \(min) or later."))
            }
        }
        version=v;build=n
    }
}

final class PreparedUpdate {
    let installed:URL, candidate:URL, version:AppVersion
    private let oldBuild:Int
    private let executableDigest:String
    private var swapped=false
    private var preserve=false
    init(installed:URL,candidate:URL,version:AppVersion,oldBuild:Int,executableDigest:String) {
        self.executableDigest=executableDigest
        self.installed=installed;self.candidate=candidate;self.version=version;self.oldBuild=oldBuild
    }
    deinit {
        if !preserve && !swapped {try? FileManager.default.removeItem(at:candidate.deletingLastPathComponent())}
    }
    func exchange()throws {
        // A prepared update can sit on disk until the user comes back. Recheck the
        // executable (including its embedded signature) and the resources it seals.
        var code:SecStaticCode?
        let flags=SecCSFlags(rawValue:0)
        let binary=candidate.appendingPathComponent("Contents/MacOS/ToDoAnything")
        guard (try? UpdateJob().digest(binary))==executableDigest,
              SecStaticCodeCreateWithPath(candidate as CFURL,flags,&code)==errSecSuccess,
              let code=code,SecStaticCodeCheckValidity(code,flags,nil)==errSecSuccess else {
            throw UpdateIssue(tr("待安装应用已发生变化，请重新获取更新。","The staged app changed. Get the update again."))
        }
        guard !swapped,try UpdateBundle(installed).build==oldBuild,
              try UpdateBundle(candidate).version==version,
              exchange_apps(installed.path,candidate.path)==0 else {
            throw UpdateIssue(tr("无法替换应用。请确认安装位置可写，并重新检查更新。","Cannot replace the app. Check the folder is writable and retry."))
        }
        swapped=true
    }
    func rollback()throws {
        guard swapped else {return}
        guard exchange_apps(installed.path,candidate.path)==0 else {
            preserve=true
            NSWorkspace.shared.activateFileViewerSelecting([candidate])
            throw UpdateIssue(tr("自动恢复失败，已在访达中显示保留的旧版。","Restore failed. The old copy is shown in Finder."))
        }
        swapped=false
    }
    func finish() {
        guard swapped else {return}
        // Keep the last working copy recoverable if a new version later has trouble.
        preserve=true
        if (try? FileManager.default.trashItem(at:candidate,resultingItemURL:nil)) != nil {
            try? FileManager.default.removeItem(at:candidate.deletingLastPathComponent())
        }
    }
}

extension UpdateJob {
    func prepare(installed:URL,local:URL?,expected:String,asset:UpdateAsset?=nil,
                 status:(String)->Void={_ in})throws->PreparedUpdate {
        let fm=FileManager.default
        let parent=installed.deletingLastPathComponent()
        let path=installed.resolvingSymlinksInPath().path
        guard installed.pathExtension=="app",path==installed.standardizedFileURL.path,
              !path.contains("/AppTranslocation/"),!path.hasPrefix("/Volumes/"),
              fm.isWritableFile(atPath:parent.path) else {
            throw UpdateIssue(tr("请先将应用拖入可写的「应用程序」文件夹，再打开它升级。","Move the app to a writable Applications folder first."))
        }
        let previous=try UpdateBundle(installed)
        let temp=try scratch(in:fm.temporaryDirectory)
        defer {try? fm.removeItem(at:temp)}
        let image=temp.appendingPathComponent("Update.dmg")
        if let local=local {
            _=try length(local)
            try fm.copyItem(at:local,to:image)
        } else if let asset=asset {
            try fetch(asset:asset,to:image)
        } else {throw UpdateIssue(tr("缺少安装包。","The package is missing."))}
        status(tr("正在核对安装包…","Verifying the package…"))
        guard try digest(image)==expected else {throw UpdateIssue(tr("SHA-256 不匹配，已拒绝此安装包。","SHA-256 mismatch. The package was rejected."))}
        let mount=temp.appendingPathComponent("volume",isDirectory:true)
        try fm.createDirectory(at:mount,withIntermediateDirectories:false)
        try check()
        try run("/usr/bin/hdiutil",["attach","-readonly","-nobrowse","-noautoopen","-mountpoint",mount.path,image.path],
                failure:tr("无法打开更新镜像。","Cannot open the update image."),cleanup:true)
        defer {
            _=try? run("/usr/bin/hdiutil",["detach",mount.path],cleanup:true)
        }
        try check()
        let source=mount.appendingPathComponent("ToDoAnything.app",isDirectory:true)
        guard try source.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {
            throw UpdateIssue(tr("安装包结构无效。","Invalid package layout."))
        }
        let next=try UpdateBundle(source)
        guard next.version>previous.version,next.build>previous.build else {
            throw UpdateIssue(tr("安装包不是更高版本，已保留当前版本。","Not a newer version. The current one is kept."))
        }
        if let asset=asset,asset.version != next.version {throw UpdateIssue(tr("发布版本和安装包不一致。","The release and package versions differ."))}
        status(tr("正在准备新版本…","Preparing the new version…"))
        let stage=try scratch(in:parent)
        let candidate=stage.appendingPathComponent("ToDoAnything.app",isDirectory:true)
        do {
            try fm.copyItem(at:source,to:candidate)
            try run("/usr/bin/codesign",["--verify","--strict","--deep","--arch","arm64",candidate.path],
                    failure:tr("应用签名或架构校验失败，已停止更新。","Signature or architecture check failed. Update stopped."))
            try check()
            let digest=try digest(candidate.appendingPathComponent("Contents/MacOS/ToDoAnything"))
            return PreparedUpdate(installed:installed,candidate:candidate,version:next.version,
                                  oldBuild:previous.build,executableDigest:digest)
        } catch {
            try? fm.removeItem(at:stage)
            throw error
        }
    }
}
