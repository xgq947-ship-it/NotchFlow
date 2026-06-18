import Foundation
import NotchFlowCore

/// 监听 workflow 投递的文件 inbox：以 kqueue（vnode）事件驱动为主——有文件写入才唤醒、近乎即时；
/// 再叠加一个低频兜底轮询，覆盖 kqueue 偶发漏报。每个 `.json` 事件文件解码 → 交给 `EventIngestor` → 删除。
/// 不用 `open`/URL Scheme，不激活 App、不抢焦点；App 一退出随进程消失。
@MainActor
final class InboxWatcher {
    private let inboxDir: URL
    private let ingestor: EventIngestor
    private let fallbackInterval: TimeInterval
    private var source: DispatchSourceFileSystemObject?
    private var fallbackTask: Task<Void, Never>?

    var isRunning: Bool {
        source != nil || fallbackTask != nil
    }

    init(inboxDir: URL, ingestor: EventIngestor, fallbackInterval: TimeInterval = 3.0) {
        self.inboxDir = inboxDir
        self.ingestor = ingestor
        self.fallbackInterval = fallbackInterval
    }

    func start() {
        guard source == nil, fallbackTask == nil else {
            return
        }
        try? FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)
        drain() // 先补读 App 启动前/上次残留的事件
        startVnodeSource()
        startFallbackPoll()
    }

    func stop() {
        source?.cancel() // cancel handler 负责关闭 fd
        source = nil
        fallbackTask?.cancel()
        fallbackTask = nil
    }

    /// 对 inbox 目录开 kqueue 监听：目录内容变化（原子 rename 投递新事件）即触发 drain。
    private func startVnodeSource() {
        let fd = open(inboxDir.path, O_EVTONLY)
        guard fd >= 0 else {
            return // 打不开就只靠兜底轮询，不致命
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.drain()
        }
        source.setCancelHandler {
            close(fd) // 按值捕获 fd，与 self 生命周期解耦，确保不泄漏
        }
        self.source = source
        source.resume()
    }

    /// 兜底轮询：低频补一刀，防 kqueue 漏报或目录监听失败时彻底收不到事件。
    private func startFallbackPoll() {
        let nanos = UInt64(fallbackInterval * 1_000_000_000)
        fallbackTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: nanos)
                self?.drain()
            }
        }
    }

    func drain() {
        let fileManager = FileManager.default
        guard let files = try? fileManager.contentsOfDirectory(
            at: inboxDir,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        // 文件名按时间戳+序号生成，字典序即时间序；只认 .json，跳过半成品 .tmp。
        let events = files
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in events {
            defer {
                try? fileManager.removeItem(at: file)
            }
            guard let data = try? Data(contentsOf: file),
                  let event = try? WorkflowEventCodec.decode(data) else {
                continue // 坏文件也会被上面的 defer 删除，避免反复重试
            }
            ingestor.ingest(event)
        }
    }
}
