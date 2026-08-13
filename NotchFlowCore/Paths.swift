import Foundation

public struct Paths: Equatable {
    public let appSupportDir: URL
    public let statusJSON: URL
    public let historyJSON: URL

    public init(appSupportDir: URL, statusJSON: URL, historyJSON: URL) {
        self.appSupportDir = appSupportDir
        self.statusJSON = statusJSON
        self.historyJSON = historyJSON
    }

    /// workflow 投递事件的收件箱：每个事件一个原子 JSON 文件，App 监听后消费并删除。
    public var inboxDir: URL {
        appSupportDir.appendingPathComponent("inbox", isDirectory: true)
    }

    /// App 运行期持有的 flock 活性锁；workflow 侧据此判断"App 是否在跑"。
    public var lockFile: URL {
        appSupportDir.appendingPathComponent("runtime.lock")
    }

    /// 本地订阅记录数据库。该文件不参与 workflow 状态上报。
    public var subscriptionsDatabase: URL {
        appSupportDir.appendingPathComponent("subscriptions.sqlite")
    }

    public static var live: Paths {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("NotchFlow", isDirectory: true)
        return Paths(
            appSupportDir: base,
            statusJSON: base.appendingPathComponent("status.json"),
            historyJSON: base.appendingPathComponent("history.json")
        )
    }

    public func writeStatus(_ event: WorkflowEvent) throws {
        try FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(event).write(to: statusJSON, options: .atomic)
    }

    public func writeHistory(_ events: [WorkflowEvent]) throws {
        try FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(events).write(to: historyJSON, options: .atomic)
    }
}
