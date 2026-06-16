import AppKit
import Carbon
import NotchFlowCore

@MainActor
final class AppServices {
    static let shared = AppServices()

    let model = NotchStatusModel()
    lazy var windowController = NotchWindowController(model: model)
    lazy var automationWindowController = AutomationListWindowController()
    lazy var urlHandler = URLSchemeHandler(model: model, windowController: windowController)

    private init() {}

    func start() {
        _ = windowController
        _ = urlHandler
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let services = AppServices.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.shouldTerminateAsDuplicateInstance() else {
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        EnvironmentController.enable()
        services.start()
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        EnvironmentController.disable()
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
