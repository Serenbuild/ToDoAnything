import AppKit

typealias Dict = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String { self[k] as? String ?? "" }
    func flag(_ k: String) -> Bool { self[k] as? Bool ?? false }
    func num(_ k: String) -> Int { self[k] as? Int ?? 0 }
}
// Calendar day offsets in the system time zone, including 23/25-hour days.
func localDay(_ extra:Int=0)->(stamp:String,weekday:Int) {
    var now=time(nil), civil=tm()
    localtime_r(&now,&civil)
    if extra != 0 {
        civil.tm_mday += Int32(extra)
        civil.tm_hour=12
        civil.tm_isdst = -1
        mktime(&civil)
    }
    var buffer=[CChar](repeating:0,count:11)
    strftime(&buffer,11,"%Y-%m-%d",&civil)
    return (String(cString:buffer),Int(civil.tm_wday))
}
func day(_ extra: Int = 0) -> String {localDay(extra).stamp}
let measuring = CommandLine.arguments.contains("--measure")
let root = measuring ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) :
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ToDoAnything")
let database = root.appendingPathComponent("Tasks.sqlite").path

// The Rust core reports errors in Chinese; translate the known ones for the English interface.
let coreErrors = [
    "任务数据无效。请检查日期、标题、清单或备注长度。": "Invalid task. Check the date, title, list and note length.",
    "请重新打开任务以加载完整备注。": "Reopen the task to load the full note.",
    "这条任务已更新。请重新打开后再编辑。": "This task has changed. Reopen it before editing.",
    "任务已更新，请重新打开。": "This task has changed. Reopen it.",
    "未知视图": "Unknown view", "未知操作": "Unknown operation",
    "存储操作未完成": "The storage operation did not finish",
    "不是 ToDoAnything 备份": "Not a ToDoAnything backup",
    "文件不完整，未合并": "Incomplete file. Nothing was merged",
    "任务数量校验失败": "Task count check failed",
    "请使用手动导出的备份": "Use a manually exported backup",
    "路径无效": "Invalid path",
]
func call(_ request: Dict) -> Dict {
    var reply = autoreleasepool { bridgeRequest(request) }
    if language == .english, let error = reply["error"] as? String { reply["error"] = coreErrors[error] ?? error }
    return reply
}
private func bridgeRequest(_ request: Dict) -> Dict {
    do {
        var data = try JSONSerialization.data(withJSONObject: request)
        data.append(0)
        let result=data.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            todo_request(database,raw.baseAddress!.assumingMemoryBound(to:CChar.self))
        }
        guard let ptr = result else { return ["error": tr("存储服务不可用", "The storage service is unavailable")] }
        defer { todo_free(ptr) }
        let reply = Data(bytesNoCopy: ptr, count: strlen(ptr), deallocator: .none)
        return try JSONSerialization.jsonObject(with: reply) as? Dict ?? ["error": tr("读取失败", "Could not read the data")]
    } catch { return ["error": error.localizedDescription] }
}

// The selected folder belongs to the user. iCloud Drive transports the snapshots.
final class Mirror {
    private(set) var folder: URL?
    private var watcher: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private(set) var busy = false
    private var again = false
    private enum Transition { case connect(URL?) }
    private var transition: Transition?
    private enum State { case local, syncing, paused, waiting, synced }
    private var state = State.local
    // Computed, so the label follows a language change.
    var status: String {
        if transition != nil { return tr("正在结束上次同步…", "Finishing previous sync…") }
        switch state {
        case .local: return tr("仅此 Mac", "This Mac only")
        case .syncing: return tr("正在同步…", "Syncing…")
        case .paused: return tr("同步暂停 · 重试", "Sync paused · Retry")
        case .waiting: return tr("等待云端下载", "Waiting for iCloud")
        case .synced: return tr("同步文件夹", "Sync folder")
        }
    }
    var changed: (() -> Void)?
    var lastError = ""

    func connect(_ url: URL?) {
        watcher?.cancel()
        watcher = nil
        pending?.cancel()
        again = false
        if busy {
            // Keep reporting the current directory until its last write finishes.
            transition = .connect(url)
            changed?()
            return
        }
        folder = url
        lastError = ""
        if !measuring { UserDefaults.standard.set(url?.path, forKey: "syncDirectory") }
        guard let dir = url else { state = .local; changed?(); return }
        let fd = open(dir.path, O_EVTONLY)
        if fd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write,.rename,.delete], queue: .main)
            src.setEventHandler { [weak self] in self?.schedule() }
            src.setCancelHandler { close(fd) }
            watcher = src
            src.resume()
        }
        run()
    }
    func schedule() {
        guard transition == nil, folder != nil else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.run() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: work)
    }
    func run() {
        guard transition == nil, let dir = folder else { return }
        if busy { again = true; return }
        busy = true
        state = .syncing
        changed?()
        DispatchQueue.global(qos: .utility).async {
            let result = Mirror.merge(dir)
            DispatchQueue.main.async {
                self.busy = false
                if case let .connect(next)? = self.transition {
                    self.transition = nil
                    self.connect(next)
                    return
                }
                if self.folder == dir {
                    self.lastError = result.str("error")
                    self.state = !self.lastError.isEmpty ? .paused :
                        (result.flag("waiting") ? .waiting : .synced)
                    self.changed?()
                }
                if self.again || self.folder != dir { self.again = false; self.schedule() }
            }
        }
    }
    static func merge(_ dir: URL) -> Dict {
        do {
            var waiting = false
            for file in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.ubiquitousItemDownloadingStatusKey]) {
                guard file.pathExtension == "todoarchive" || file.lastPathComponent.hasSuffix(".todoarchive.icloud") else { continue }
                if try file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus == .notDownloaded {
                    try FileManager.default.startDownloadingUbiquitousItem(at: file)
                    waiting = true
                }
            }
            if waiting { return ["waiting":true] }
            return call(["cmd":"sync","path":dir.path])
        } catch { return ["error":error.localizedDescription] }
    }
}
