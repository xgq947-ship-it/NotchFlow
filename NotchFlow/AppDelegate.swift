import AppKit
import Carbon
import NotchFlowCore

@MainActor
final class AppServices {
    static let shared = AppServices()

    let model = NotchStatusModel()
    lazy var windowController = NotchWindowController(model: model)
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
}
