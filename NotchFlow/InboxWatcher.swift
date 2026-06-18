import Foundation
import NotchFlowCore

/// 监听 workflow 投递的文件 inbox：纯 MainActor 轮询（App 在跑时才存在的轻量循环），
/// 每个 `.json` 事件文件解码 → 交给 `EventIngestor` → 删除。
/// 不用 `open`/URL Scheme，不激活 App、不抢焦点；App 一退出循环随进程消失。
@MainActor
final class InboxWatcher {
    private let inboxDir: URL
    private let ingestor: EventIngestor
    private let interval: TimeInterval
    private var task: Task<Void, Never>?

    var isRunning: Bool {
        task != nil
    }

    init(inboxDir: URL, ingestor: EventIngestor, interval: TimeInterval = 0.5) {
        self.inboxDir = inboxDir
        self.ingestor = ingestor
        self.interval = interval
    }

    func start() {
        guard task == nil else {
            return
        }
        try? FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)
        drain() // 先补读 App 启动前/上次残留的事件
        let nanos = UInt64(interval * 1_000_000_000)
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: nanos)
                self?.drain()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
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
