import AppKit

func rejects(_ expected:String,_ action:()throws->Void) {
    do {try action();fatalError("Unexpected acceptance: \(expected)")}
    catch {precondition(error.localizedDescription.contains(expected),error.localizedDescription)}
}
func runTests()throws {
    precondition(Language.resolve(saved:nil,preferred:["zh-Hant-TW"]) == .chinese)
    precondition(Language.resolve(saved:nil,preferred:["fr-FR"]) == .english)
    precondition(Language.resolve(saved:"zh-Hans",preferred:["en-US"]) == .chinese)
    precondition(Language.resolve(saved:"en",preferred:["zh-Hans-CN"]) == .english)
    language = .english
    let cancelled=UpdateJob();cancelled.cancel()
    rejects("cancelled"){try cancelled.check()}
    language = .chinese
    let old=AppVersion("0.4.0")!
    precondition(AppVersion("0.10.0")! > AppVersion("0.9.9")!)
    for invalid in ["1.2","0.4.0-beta","-1.1.1","1.0.0/..","a.b.c"] {precondition(AppVersion(invalid)==nil)}
    let fm=FileManager.default, job=UpdateJob()
    let root=URL(fileURLWithPath:fm.currentDirectoryPath).resolvingSymlinksInPath()
    let installed=root.appendingPathComponent("build/upgrade test/ToDoAnything.app")
    let target=try UpdateBundle(root.appendingPathComponent("build/ToDoAnything.app"))
    let current=target.version
    let image=root.appendingPathComponent(CommandLine.arguments[1])
    let hash=try job.digest(image)
    let bytes=try job.length(image)
    let release:[String:Any]=["draft":false,"prerelease":true,"tag_name":"v\(current)-preview",
        "assets":[["id":42,"name":image.lastPathComponent,"state":"uploaded","size":bytes,"digest":"sha256:"+hash]]]
    func latest(_ item:[String:Any],_ app:AppVersion=old)throws->UpdateAsset? {
        try UpdateAsset.latest(JSONSerialization.data(withJSONObject:[item]),after:app)
    }
    let found=try latest(release)
    precondition(found?.preview==true && found?.version==current && found?.digest==hash && found?.size==bytes)
    let same=try latest(release,current)
    precondition(same==nil)
    var draft=release;draft["draft"]=true
    let hidden=try latest(draft)
    precondition(hidden==nil)
    var missing=release;missing["assets"]=[]
    rejects("缺少"){_=try latest(missing)}
    let stopped=UpdateJob();stopped.cancel()
    rejects("取消"){try stopped.check()}
    rejects("不匹配"){_=try job.prepare(installed:installed,local:image,expected:String(repeating:"0",count:64))}
    print("Update checks passed: numeric versions, draft, cancel, missing asset, wrong checksum")
    let online=UpdateJob()
    online.response={route,accept,output in
        precondition(route=="repos/Serenbuild/ToDoAnything/releases?per_page=30")
        precondition(accept=="application/vnd.github+json")
        try JSONSerialization.data(withJSONObject:[release]).write(to:output)
    }
    let (empty,asset)=try online.latest(after:old)
    guard !empty,let asset=asset else {fatalError("No release")}
    online.response={_,_,output in try Data([1,2]).write(to:output)}
    rejects("不完整"){_=try online.prepare(installed:installed,local:nil,expected:hash,asset:asset)}
    online.response={route,accept,output in
        precondition(route=="repos/Serenbuild/ToDoAnything/releases/assets/42")
        precondition(accept=="application/octet-stream")
        try fm.copyItem(at:image,to:output)
    }
    let remote=try online.prepare(installed:installed,local:nil,expected:asset.digest,asset:asset)
    try remote.exchange()
    try remote.rollback()
    try Data([1,2,3]).write(to:remote.candidate.appendingPathComponent("Contents/Resources/AppIcon.icns"))
    rejects("发生变化"){try remote.exchange()}
    print("Update checks passed: staged resource tampering rejected")
    print("Update checks passed: simulated release and asset requests, short download rejection, verified DMG")
    let update=try job.prepare(installed:installed,local:image,expected:hash)
    try update.exchange()
    let upgraded=try UpdateBundle(installed)
    precondition(upgraded.version==current && upgraded.build==target.build)
    try update.rollback()
    let previous=try UpdateBundle(installed)
    precondition(previous.version==old && previous.build==5)
    try update.exchange()
    rejects("更高版本"){_=try job.prepare(installed:installed,local:image,expected:hash)}
    let config=NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance=true
    config.arguments=["--measure"]
    var launched:NSRunningApplication?
    var done=false
    NSWorkspace.shared.openApplication(at:installed,configuration:config){app,error in
        if let error=error {print(error.localizedDescription)}
        launched=app;done=true
    }
    let deadline=Date().addingTimeInterval(25)
    while (!done || launched?.isTerminated==false) && Date()<deadline {
        RunLoop.current.run(until:Date().addingTimeInterval(0.1))
    }
    precondition(launched != nil && launched?.isTerminated==true)
    try update.rollback()
    print("Update checks passed: actual DMG, staged signature, replacement, rollback, same version rejection and Launch Services")
}
do {try runTests()} catch {fatalError(error.localizedDescription)}
