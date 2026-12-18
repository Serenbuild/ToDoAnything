import AppKit

typealias Dict = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String { self[k] as? String ?? "" }
    func flag(_ k: String) -> Bool { self[k] as? Bool ?? false }
    func num(_ k: String) -> Int { self[k] as? Int ?? 0 }
}
func day(_ extra: Int = 0) -> String {
    let cal = Calendar(identifier: .gregorian)
    let c = cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: extra, to: Date())!)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
let measuring = CommandLine.arguments.contains("--measure")
let root = measuring ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) :
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ToDoAnything")
let database = root.appendingPathComponent("Tasks.sqlite").path

func call(_ request: Dict) -> Dict {
    do {
        let data = try JSONSerialization.data(withJSONObject: request)
        let input = String(decoding: data, as: UTF8.self)
        guard let ptr = todo_request(database, input) else { return ["error": "存储服务不可用"] }
        defer { todo_free(ptr) }
        let reply = Data(bytesNoCopy: ptr, count: strlen(ptr), deallocator: .none)
        return try JSONSerialization.jsonObject(with: reply) as? Dict ?? ["error": "读取失败"]
    } catch { return ["error": error.localizedDescription] }
}

// The selected folder belongs to the user. iCloud Drive transports the snapshots.
final class Mirror {
    private(set) var folder: URL?
    private var watcher: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var busy = false
    private var again = false
    var status = "仅此 Mac"
    var changed: (() -> Void)?
    var lastError = ""

    func connect(_ url: URL?) {
        watcher?.cancel()
        watcher = nil
        pending?.cancel()
        folder = url
        lastError = ""
        if !measuring { UserDefaults.standard.set(url?.path, forKey: "syncDirectory") }
        guard let dir = url else { status = "仅此 Mac"; changed?(); return }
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
        guard folder != nil else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.run() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: work)
    }
    func run() {
        guard let dir = folder else { return }
        if busy { again = true; return }
        busy = true
        status = "正在同步…"
        changed?()
        DispatchQueue.global(qos: .utility).async {
            let result = Mirror.merge(dir)
            DispatchQueue.main.async {
                self.busy = false
                if self.folder == dir {
                    self.lastError = result.str("error")
                    self.status = !self.lastError.isEmpty ? "同步暂停 · 重试" :
                        (result.flag("waiting") ? "等待云端下载" : "同步文件夹")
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
