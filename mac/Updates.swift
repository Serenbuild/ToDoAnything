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
            catch {next = .failed((error as? UpdateIssue)?.message ?? "操作未完成，请确认网络、磁盘空间和安装目录权限。")}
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
        phase = .working(local==nil ? "正在下载更新…":"正在读取安装包…")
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
        panel.title="本地升级"
        panel.message="选择新版 DMG，并粘贴从可信发布方单独取得的 SHA-256 校验码。"
        panel.allowedContentTypes=[UTType(filenameExtension:"dmg") ?? .diskImage]
        panel.allowsMultipleSelection=false;panel.canChooseDirectories=false
        panel.prompt="校验安装包"
        let field=NSTextField(frame:R(x:0,y:0,width:380,height:26))
        field.placeholderString="粘贴 64 位 SHA-256 校验码"
        field.usesSingleLineMode=true
        panel.accessoryView=field
        panel.isAccessoryViewDisclosed=true
        guard panel.runModal() == .OK,let url=panel.url else {return}
        guard let hash=UpdateAsset.checksum(field.stringValue) else {
            hint="请填写发布方提供的 64 位校验码。"
            return
        }
        stage(local:url,hash:hash)
    }
    func install(_ prepared:PreparedUpdate) {
        guard let board=owner,!active else {return}
        guard !board.hasUpdateDraft else {hint="还有未保存的内容，请先返回处理，再来安装。";return}
        guard !board.mirror.busy else {hint="同步尚未完成，请稍后再试。";return}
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
                    do {try prepared.rollback();self.phase = .failed("新版无法启动，已恢复原版本。")}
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
        case .idle:return ("应用更新","检查 GitHub 上的已发布版本，或从本地 DMG 升级。","检查更新")
        case .checking:return ("正在检查更新…","只查询 ToDoAnything 的发布页。","取消检查")
        case .empty:return ("暂无可用版本","仓库尚未发布安装包，也可以从本地升级。","重新检查")
        case .current:return ("已是最新版本","没有发现更高的可用版本。","重新检查")
        case .available(let a):
            let size=String(format:"%.1f",Double(a.size)/1000000)
            let kind=a.preview ? "发现预览版" : "发现新版本"
            return ("\(kind) \(a.version)","Apple Silicon  ·  \(size) MB  ·  下载后先校验，再确认重启。","下载更新")
        case .working(let label):return (label,"可以返回继续使用，完成后再来安装。","取消")
        case .ready(let item):return ("版本 \(item.version) 已就绪","校验已通过。重启后保留本机任务和偏好设置。","安装并重启")
        case .installing:return ("正在启动新版…","请保持应用打开。","正在安装")
        case .failed(let detail):return ("更新未完成",detail,"重试检查")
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
        label("应用更新",r.minX+43,r.midY,14,c.text,.semibold)
        label("v"+Updates.current,r.minX+112,r.midY,12,c.quiet,.medium)
        var hint="管理更新"
        switch updates.phase {
        case .working,.checking: hint="查看进度"
        case .ready:hint="安装并重启"
        case .available:hint="发现新版"
        default:break
        }
        label(hint,r.maxX-34,r.midY,12,c.accent,.semibold,112,right:true)
        label("›",r.maxX-23,r.midY,17,c.accent)
    }
    func paintUpdates(_ c:Ink) {
        let x=side+30, mid=(side+w)/2
        pageTitle("应用更新",x,94,c)
        box(backRect,c.tint,9);centered("返回",backRect.midX,backRect.midY,13,c.accent,.semibold)
        let r=R(x:x,y:133,width:w-x-30,height:264)
        box(r,c.side,15);box(r,c.rule,15,stroke:1)
        box(R(x:mid-24,y:157,width:48,height:48),c.accent,14)
        line([P(x:mid-12,y:181),P(x:mid-3,y:190),P(x:mid+12,y:173)],c.onAccent,3.6)
        box(R(x:mid-13,y:169,width:5,height:5),c.onAccent,2.5)
        let (title,detail,button)=updates.labels
        centered(title,mid,232,20,c.text,.bold)
        centered("当前版本  "+Updates.current,mid,258,12,c.quiet,.medium)
        let info=updates.hint.isEmpty ? detail:updates.hint
        label(info,max(x+12,mid-measure(info,12,.regular)/2),282,12,updates.hint.isEmpty ? c.quiet:c.coral,.regular,r.width-24)
        box(actionButton,c.accent,10)
        centered(button,mid,actionButton.midY,13,c.onAccent,.semibold)
        if !updates.active {
            let alternate:String
            switch updates.phase {case .ready,.available:alternate="暂不更新";default:alternate="选择本地安装包…"}
            centered(alternate,mid,alternativeButton.midY,12,c.accent,.medium)
        }
        label("更新来源",x,423,13,c.text,.semibold)
        label("Serenbuild / ToDoAnything  ·  GitHub Releases",x,448,12,c.quiet,.medium)
        label("仅手动检查。私有仓库需在 GitHub CLI 登录有读取权限的账号。",x,470,12,c.quiet,.regular,r.width)
        label("本地升级需使用可信来源的 DMG 和独立提供的 SHA-256 校验码。",x,490,12,c.quiet,.regular,r.width)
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
