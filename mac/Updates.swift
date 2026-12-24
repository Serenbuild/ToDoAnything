import AppKit
import UniformTypeIdentifiers

final class Updates {
    enum Phase {
        case idle, checking, empty, current, available(UpdateAsset), working(String)
        case ready(PreparedUpdate), installing, failed(String)
    }
    static let current=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    weak var owner:Board?
    var job:UpdateJob?
    var phase:Phase = .idle {didSet {hint="";owner?.needsDisplay=true}}
    var hint="" {didSet {owner?.needsDisplay=true}}
    var installing:Bool {if case .installing=phase {return true};return false}
    var active:Bool {job != nil || installing}
    init(_ board:Board){owner=board}
    func cancel() {
        guard !installing else {return}
        job?.cancel();job=nil;phase = .idle
    }
    func start(_ action:@escaping (UpdateJob)throws->Phase) {
        guard !active else {return}
        let work=UpdateJob()
        job=work
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let next:Phase
            do {next=try action(work)}
            catch {next = .failed((error as? UpdateIssue)?.message ?? tr("操作未完成，请确认网络、磁盘空间和安装目录权限。","Failed. Check the network, disk space and folder access."))}
            DispatchQueue.main.async { [weak self] in
                guard let self=self,self.job===work else {return}
                self.job=nil
                self.phase=next
            }
        }
    }
    func check() {
        guard !active,let current=AppVersion(Self.current) else {return}
        phase = .checking
        start {work in
            let (empty,release)=try work.latest(after:current)
            if empty {return .empty}
            if let release=release {return .available(release)}
            return .current
        }
    }
    func stage(local:URL?=nil,hash:String,asset:UpdateAsset?=nil) {
        guard !active else {return}
        let installed=Bundle.main.bundleURL
        phase = .working(local==nil ? tr("正在下载更新…","Downloading update…"):tr("正在读取安装包…","Reading the package…"))
        start {[weak self] work in
            let package=try work.prepare(installed:installed,local:local,expected:hash,asset:asset){text in
                DispatchQueue.main.async { [weak self] in
                    guard let self=self,self.job===work else {return}
                    self.phase = .working(text)
                }
            }
            return .ready(package)
        }
    }
    func chooseLocal() {
        guard !active else {return}
        let panel=NSOpenPanel()
        panel.title=tr("本地升级","Upgrade from a file")
        panel.message=tr("选择新版 DMG，并粘贴从可信发布方单独取得的 SHA-256 校验码。","Choose the new DMG and paste the SHA-256 obtained separately from a trusted publisher.")
        panel.allowedContentTypes=[UTType(filenameExtension:"dmg") ?? .diskImage]
        panel.allowsMultipleSelection=false;panel.canChooseDirectories=false
        panel.prompt=tr("校验安装包","Verify")
        let field=NSTextField(frame:R(x:0,y:0,width:380,height:26))
        field.placeholderString=tr("粘贴 64 位 SHA-256 校验码","Paste the 64-character SHA-256")
        field.usesSingleLineMode=true
        panel.accessoryView=field
        panel.isAccessoryViewDisclosed=true
        guard panel.runModal() == .OK,let url=panel.url else {return}
        guard let hash=UpdateAsset.checksum(field.stringValue) else {
            hint=tr("请填写发布方提供的 64 位校验码。","Enter the publisher's 64-character checksum.")
            return
        }
        stage(local:url,hash:hash)
    }
    func install(_ prepared:PreparedUpdate) {
        guard let board=owner,!active else {return}
        guard !board.hasUpdateDraft else {hint=tr("还有未保存的内容，请先返回处理，再来安装。","Save or discard your draft, then install.");return}
        guard !board.mirror.busy else {hint=tr("同步尚未完成，请稍后再试。","Sync is still running. Try again shortly.");return}
        phase = .installing
        board.window?.standardWindowButton(.closeButton)?.isEnabled=false
        do {try prepared.exchange()} catch {
            board.window?.standardWindowButton(.closeButton)?.isEnabled=true
            phase = .failed(error.localizedDescription)
            return
        }
        let options=NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance=true
        NSWorkspace.shared.openApplication(at:prepared.installed,configuration:options) {app,error in
            DispatchQueue.main.async {
                board.window?.standardWindowButton(.closeButton)?.isEnabled=true
                guard error==nil,let app=app,!app.isTerminated,app.processIdentifier != getpid() else {
                    do {try prepared.rollback();self.phase = .failed(tr("新版无法启动，已恢复原版本。","The new version did not start. The old one was restored."))}
                    catch {self.phase = .failed(error.localizedDescription)}
                    return
                }
                prepared.finish()
                self.phase = .idle
                NSApp.terminate(nil)
            }
        }
    }
    func primary() {
        switch phase {
        case .available(let file):stage(hash:file.digest,asset:file)
        case .ready(let package):install(package)
        case .working,.checking:cancel()
        case .installing:break
        default:check()
        }
    }
    var labels:(String,String,String) {
        switch phase {
        case .idle:return (tr("应用更新","App Updates"),tr("检查 GitHub 上的已发布版本，或从本地 DMG 升级。","Check GitHub releases or upgrade from a local DMG."),tr("检查更新","Check"))
        case .checking:return (tr("正在检查更新…","Checking for updates…"),tr("只查询 ToDoAnything 的发布页。","Only the ToDoAnything releases are queried."),tr("取消检查","Cancel"))
        case .empty:return (tr("暂无可用版本","No releases yet"),tr("仓库尚未发布安装包，也可以从本地升级。","No package is published. You can upgrade locally."),tr("重新检查","Check again"))
        case .current:return (tr("已是最新版本","You are up to date"),tr("没有发现更高的可用版本。","No newer version was found."),tr("重新检查","Check again"))
        case .available(let a):
            let size=String(format:"%.1f",Double(a.size)/1000000)
            let kind=a.preview ? tr("发现预览版","Preview available") : tr("发现新版本","Update available")
            return ("\(kind) \(a.version)","Apple Silicon  ·  \(size) MB  ·  "+tr("下载后先校验，再确认重启。","Verified before install."),tr("下载更新","Download"))
        case .working(let label):return (label,tr("可以返回继续使用，完成后再来安装。","You can go back and install when it is ready."),tr("取消","Cancel"))
        case .ready(let item):return (tr("版本 \(item.version) 已就绪","Version \(item.version) is ready"),tr("校验已通过。重启后保留本机任务和偏好设置。","Verified. Tasks and preferences are kept."),tr("安装并重启","Install & Relaunch"))
        case .installing:return (tr("正在启动新版…","Starting the new version…"),tr("请保持应用打开。","Keep the app open."),tr("正在安装","Installing"))
        case .failed(let detail):return (tr("更新未完成","Update failed"),detail,tr("重试检查","Try again"))
        }
    }
}

extension Board {
    var hasUpdateDraft:Bool {
        mode=="edit" || !quickField.stringValue.isEmpty || (mode=="folder" && fields.first?.stringValue.isEmpty==false)
    }
    var upgradeRow:R {R(x:side+30,y:453,width:w-side-60,height:53)}
    var actionButton:R {R(x:(side+w)/2-63,y:303,width:126,height:37)}
    var alternativeButton:R {R(x:(side+w)/2-80,y:349,width:160,height:30)}
    @objc func checkUpdates() {
        guard importing==nil else {return}
        showSettings()
        updateOpen=true
        switch updates.phase {
        case .idle,.failed,.empty,.current:updates.check()
        default:break
        }
        needsDisplay=true
    }
    func paintUpdateRow(_ c:Ink) {
        let r=upgradeRow
        box(r,c.side,12);box(r,c.rule,12,stroke:1)
        glyph("sync",r.minX+23,r.midY,c.accent)
        let title=tr("应用更新","App Updates")
        label(title,r.minX+43,r.midY,14,c.text,.semibold)
        label("v"+Updates.current,r.minX+max(112,55+measure(title,14,.semibold)),r.midY,12,c.quiet,.medium)
        var hint=tr("管理更新","Manage")
        switch updates.phase {
        case .working,.checking: hint=tr("查看进度","View progress")
        case .ready:hint=tr("安装并重启","Install & Relaunch")
        case .available:hint=tr("发现新版","Update available")
        default:break
        }
        label(hint,r.maxX-34,r.midY,12,c.accent,.semibold,112,right:true)
        label("›",r.maxX-23,r.midY,17,c.accent)
    }
    func paintUpdates(_ c:Ink) {
        let x=side+30, mid=(side+w)/2
        pageTitle(tr("应用更新","App Updates"),x,94,c)
        box(backRect,c.tint,9);centered(tr("返回","Back"),backRect.midX,backRect.midY,13,c.accent,.semibold)
        let r=R(x:x,y:133,width:w-x-30,height:264)
        box(r,c.side,15);box(r,c.rule,15,stroke:1)
        box(R(x:mid-24,y:157,width:48,height:48),c.accent,14)
        line([P(x:mid-12,y:181),P(x:mid-3,y:190),P(x:mid+12,y:173)],c.onAccent,3.6)
        box(R(x:mid-13,y:169,width:5,height:5),c.onAccent,2.5)
        let (title,detail,button)=updates.labels
        centered(title,mid,232,20,c.text,.bold)
        centered(tr("当前版本  ","Current version  ")+Updates.current,mid,258,12,c.quiet,.medium)
        let info=updates.hint.isEmpty ? detail:updates.hint
        label(info,max(x+12,mid-measure(info,12,.regular)/2),282,12,updates.hint.isEmpty ? c.quiet:c.coral,.regular,r.width-24)
        box(actionButton,c.accent,10)
        centered(button,mid,actionButton.midY,13,c.onAccent,.semibold)
        if !updates.active {
            let alternate:String
            switch updates.phase {case .ready,.available:alternate=tr("暂不更新","Not now");default:alternate=tr("选择本地安装包…","Choose a local package…")}
            centered(alternate,mid,alternativeButton.midY,12,c.accent,.medium)
        }
        label(tr("更新来源","Update source"),x,423,13,c.text,.semibold)
        label("Serenbuild / ToDoAnything  ·  GitHub Releases",x,448,12,c.quiet,.medium)
        label(tr("仅手动检查。私有仓库需在 GitHub CLI 登录有读取权限的账号。","Manual checks only. Private repos need a signed-in GitHub CLI."),x,470,12,c.quiet,.regular,r.width)
        label(tr("本地升级需使用可信来源的 DMG 和独立提供的 SHA-256 校验码。","Local upgrades need a trusted DMG and its separate SHA-256."),x,490,12,c.quiet,.regular,r.width)
    }
    func updateClick(_ p:P) {
        if updates.installing {return}
        if backRect.contains(p) {updateOpen=false;needsDisplay=true;return}
        if settingsRect.contains(p) {leaveSettings();return}
        if actionButton.contains(p) {updates.primary();return}
        if alternativeButton.contains(p) && !updates.active {
            switch updates.phase {
            case .ready,.available:updates.cancel()
            default: updates.chooseLocal()
            }
        }
    }
}
