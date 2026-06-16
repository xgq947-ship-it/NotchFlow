import Foundation

public struct Paths {
    public let appSupportDir: URL
    public let statusJSON: URL
    public let historyJSON: URL

    public init(appSupportDir: URL, statusJSON: URL, historyJSON: URL) {
        self.appSupportDir = appSupportDir
        self.statusJSON = statusJSON
        self.historyJSON = historyJSON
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
