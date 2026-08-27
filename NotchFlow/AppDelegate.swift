import AppKit
import Carbon
import NotchFlowCore

@MainActor
final class AppServices {
    static let shared = AppServices()

    let paths = Paths.live
    let model = NotchStatusModel()
    lazy var launchAtLoginController = LaunchAtLoginController()
    lazy var statusItemController = StatusItemController(
        model: model,
        launchAtLoginController: launchAtLoginController
    )
    lazy var windowController = NotchWindowController(model: model)
    lazy var automationWindowController = AutomationListWindowController()
    lazy var subscriptionWindowController = SubscriptionWindowController(
        databaseURL: paths.subscriptionsDatabase
    )
    lazy var ingestor = EventIngestor(model: model, windowController: windowController)
    lazy var urlHandler = URLSchemeHandler(ingestor: ingestor)
    lazy var inboxWatcher = InboxWatcher(inboxDir: paths.inboxDir, ingestor: ingestor)
    lazy var diagnosticsWindowController = DiagnosticsWindowController { [weak self] in
        guard let self else {
            return DiagnosticsSnapshot(
                version: ReleaseInfo.version,
                build: ReleaseInfo.build,
                interfaceVersion: ReleaseInfo.interfaceVersion,
                appPath: Bundle.main.bundlePath,
                paths: Paths.live,
                isInboxListening: false,
                launchAtLoginEnabled: false
            )
        }
        self.launchAtLoginController.refresh()
        return DiagnosticsSnapshot(
            version: ReleaseInfo.version,
            build: ReleaseInfo.build,
            interfaceVersion: ReleaseInfo.interfaceVersion,
            appPath: Bundle.main.bundlePath,
            paths: self.paths,
            isInboxListening: self.inboxWatcher.isRunning,
            launchAtLoginEnabled: self.launchAtLoginController.isEnabled
        )
    }
    private let liveLock = LiveLock()

    private init() {}

    func start() {
        statusItemController.install()
        _ = windowController
        _ = urlHandler
        // 先持有活性锁（重试覆盖重复实例终止时的锁交接），再启动文件 inbox 监听。
        acquireLiveLock(retriesRemaining: 5)
        inboxWatcher.start()
    }

    func stop() {
        inboxWatcher.stop()
        liveLock.release()
    }

    private func acquireLiveLock(retriesRemaining: Int) {
        if liveLock.acquire(at: paths.lockFile) {
            return
        }
        guard retriesRemaining > 0 else {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.acquireLiveLock(retriesRemaining: retriesRemaining - 1)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let services = AppServices.shared

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Self.shouldTerminateAsDuplicateInstance() {
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        services.start()
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        services.automationWindowController.show()
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            services.automationWindowController.show()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        services.stop()
        NSAppleEventManager.shared().removeEventHandler(
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        guard
            let rawURL = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
            let url = URL(string: rawURL)
        else {
            return
        }
        services.urlHandler.handle(url)
    }

    private static func shouldTerminateAsDuplicateInstance() -> Bool {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else {
            return false
        }

        let runningApplications = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleIdentifier)
            .map {
                RunningApplicationSnapshot(
                    processIdentifier: $0.processIdentifier,
                    bundleIdentifier: $0.bundleIdentifier,
                    launchDate: $0.launchDate
                )
            }

        return SingleInstancePolicy.shouldTerminateCurrentProcess(
            currentProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
            bundleIdentifier: bundleIdentifier,
            runningApplications: runningApplications
        )
    }
}
