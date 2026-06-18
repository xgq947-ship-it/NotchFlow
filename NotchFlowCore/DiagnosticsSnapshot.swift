public struct DiagnosticsSnapshot: Equatable {
    public let version: String
    public let build: String
    public let interfaceVersion: String
    public let appPath: String
    public let paths: Paths
    public let isInboxListening: Bool
    public let launchAtLoginEnabled: Bool

    public init(
        version: String,
        build: String,
        interfaceVersion: String,
        appPath: String,
        paths: Paths,
        isInboxListening: Bool,
        launchAtLoginEnabled: Bool
    ) {
        self.version = version
        self.build = build
        self.interfaceVersion = interfaceVersion
        self.appPath = appPath
        self.paths = paths
        self.isInboxListening = isInboxListening
        self.launchAtLoginEnabled = launchAtLoginEnabled
    }

    public var versionLine: String {
        "版本号：\(version)"
    }

    public var buildLine: String {
        "Build：\(build)"
    }

    public var interfaceLine: String {
        "接口版本：\(interfaceVersion)"
    }

    public var appPathLine: String {
        "App 路径：\(appPath)"
    }

    public var inboxPathLine: String {
        "inbox 路径：\(paths.inboxDir.path)"
    }

    public var lockPathLine: String {
        "活性锁路径：\(paths.lockFile.path)"
    }

    public var listenerLine: String {
        "inbox 监听：\(isInboxListening ? "运行中" : "未运行")"
    }

    public var launchAtLoginLine: String {
        "开机自动启动：\(launchAtLoginEnabled ? "开启" : "关闭")"
    }
}
